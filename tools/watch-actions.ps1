# tools\watch-actions.ps1 - the actions the dvcl dev watcher may run (read again at every request, so a change
# here needs no watcher restart). Results: one digest line per step with DURATION_S (see tools\watch.ps1).
#   test          selftest + offline-scan check; restarts the dvcl window if all pass
#   full          every check the release runs (selftest, arguments, Diversion data, selection, window self-check)
#   close-unreal  asks the open Unreal editor to quit: refused if it holds unsaved changes (never killed)
#   open-unreal   opens the workspace's Unreal project
#   link          build + install the Unreal link: closes Unreal first (as close-unreal) and reopens it after
#   restart       restart the dvcl window
#   probe         read-only Diversion command help (dv log / branch / merge / show), to tests\probe-dv.log
#   (a PC Runner job: tools\job.ps1 <action> runs one of these without the watcher, same results in _run)
#   timings       where the time goes: dv call durations from the workspace's dvcl log, to tests\timings.log
#   release       'full', then commit + tag (VERSION) + push, only if all pass and no private word is staged
#   publish       selftest, then the release's commit + tag + push (after a 'release' whose checks all passed)
#   checks        every check of 'full', the dvcl window left open (no close, no restart)
#   selftest      selftest only (the dvcl window is left as it is)
#   fix-folders-dry  what 'dvcl fix-folders' would change in the workspace (read only), to tests\fix-folders.log
#   push-branch   selftest, then commit to the branch named in _run\branch.txt (message _run\commit-message.txt)
#                 and push that branch, only if no private word is staged; never main, no tag

function Local-Setting([string]$name) { $f = Join-Path $RunDir $name; if (Test-Path -LiteralPath $f) { return ([string](Get-Content -LiteralPath $f -TotalCount 1)).Trim() }; return '' }
function Step([string]$name, [scriptblock]$sb) {
    $sw = [Diagnostics.Stopwatch]::StartNew(); $res = 'OK'; $info = ''
    try { $info = (@(& $sb) | ForEach-Object { [string]$_ }) -join ' | ' } catch { $res = 'FAIL'; $info = $_.Exception.Message }
    $line = 'STEP {0} {1} DURATION_S {2} :: {3}' -f $name, $res, [int]$sw.Elapsed.TotalSeconds, (($info -replace "`r?`n", ' | ') -replace '\s+', ' ')
    $script:Digest.Add($line); Write-Host $line
    return ($res -eq 'OK')
}
function Need-Workspace { $ws = Local-Setting 'workspace.txt'; if (-not $ws -or -not (Test-Path -LiteralPath $ws)) { throw 'no workspace: put its folder in _run\workspace.txt' }; return $ws }

function Do-Selftest {
    $o = @(cmd /c "`"$RepoDir\dvcl.cmd`" selftest" 2>&1 | ForEach-Object { [string]$_ })
    [System.IO.File]::WriteAllLines((Join-Path $RepoDir 'tests\selftest.log'), [string[]]$o)
    if (-not ($o -match 'SELFTEST:')) { throw ('no result: ' + ((@($o) | Select-Object -Last 4) -join ' | ')) }
    $f = @($o | Where-Object { $_ -like 'FAIL*' }); $sum = (@($o | Where-Object { $_ -like 'SELFTEST:*' }) -join '')
    if ($f.Count -or $sum -notlike '*, 0 failed') { throw ($sum + ' :: ' + ($f -join ' || ')) }
    return $sum
}
function Do-CheckIgnore { $ws = Need-Workspace; return (powershell -NoProfile -ExecutionPolicy Bypass -File "$RepoDir\tests\check-ignore.ps1" $ws 2>&1 | Select-Object -Last 1) }
function Do-Args {
    $ga = @(cmd /c "`"$RepoDir\tests\args.cmd`"" 2>&1 | ForEach-Object { [string]$_ })
    if ($ga.Count -ne 2 -or $ga[0] -cne 'ARGS 15 :: silo_work | Silo | pass | 2 | (Sam): | bzn | - | tower, | cornice; | (LiDAR | mirrors | LAS | Y). | Config: | on.' -or $ga[1] -cne 'ARGS 3 :: default | Silo pass 3 (Sam, photos): roof + lantern & dock, 50% off | -y') { throw ($ga -join ' || ') }
    return 'arguments as typed'
}
function Do-CheckDv { $ws = Need-Workspace; $l = [string](powershell -NoProfile -ExecutionPolicy Bypass -File "$RepoDir\tests\check-dv.ps1" $ws 2>&1 | Select-Object -Last 1); if ($l -notlike '*, 0 problem(s)') { throw $l }; return $l }
function Do-Selection {
    powershell -NoProfile -ExecutionPolicy Bypass -STA -File "$RepoDir\tests\screenshot.ps1" | Out-Null
    $dm = @(Select-String -Path "$RepoDir\tests\gui-selfcheck-demo.txt" -Pattern 'tick boxes|click|select all|  clear|selection kept' | ForEach-Object { $_.Line })
    if ($dm.Count -lt 8 -or @($dm | Where-Object { $_ -notlike 'PASS*' }).Count) { throw ($dm -join ' || ') }
    return ([string]$dm.Count + ' selection checks')
}
function Do-RunAll {
    $ws = Need-Workspace
    cmd /c "`"$RepoDir\tests\run.cmd`" `"$ws`"" | Out-Null
    $f = @(Select-String -Path "$RepoDir\tests\last-run.txt" -Pattern 'FAIL  ' -SimpleMatch | ForEach-Object { $_.Line })
    $s = @(Select-String -Path "$RepoDir\tests\last-run.txt" -Pattern 'SELFTEST:|GUI SELFCHECK' | ForEach-Object { $_.Line })
    if ($f.Count) { throw (($s -join ' | ') + ' :: ' + ($f -join ' || ')) }
    return ($s -join ' | ')
}
function Stop-Window {
    $pat = '*dvcl-gui' + '.ps1*'
    $old = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like $pat -and $_.CommandLine -notlike '*SelfCheck*' })
    foreach ($p in $old) { Stop-Process -Id $p.ProcessId -Force }
    return $old.Count
}
function Do-Restart { $n = Stop-Window; Start-Sleep 1; Start-Process (Join-Path $RepoDir 'dvcl.exe'); return ('dvcl window restarted (' + $n + ' closed)') }

# ---- Unreal: closed only by asking the editor itself (Python remote execution through dvcl), never killed
function Ue-Core { . (Join-Path $RepoDir 'src\DvclCore.ps1'); Set-DvRoot (Find-DvRoot (Need-Workspace)) }
function Do-CloseUnreal {
    if (-not (Get-Process UnrealEditor -ErrorAction SilentlyContinue)) { return 'Unreal was not open' }
    . Ue-Core
    $py = "import unreal`nd = [p.get_name() for p in unreal.EditorLoadingAndSavingUtils.get_dirty_content_packages()] + [p.get_name() for p in unreal.EditorLoadingAndSavingUtils.get_dirty_map_packages()]`nif d:`n    print('UNSAVED ' + str(len(d)) + ': ' + ', '.join(d[:8]))`nelse:`n    print('QUITTING')`n    unreal.SystemLibrary.quit_editor()"
    $r = Invoke-Ue $py
    $uns = @($r.Lines | Where-Object { $_ -like 'UNSAVED*' })
    if ($uns.Count) { throw ('Unreal not closed, it has unsaved changes: ' + $uns[0] + ' - save in Unreal, then ask again') }
    if (-not (@($r.Lines) -contains 'QUITTING')) { throw ('Unreal did not answer (' + $r.State + '): close it yourself') }
    for ($i = 0; $i -lt 60; $i++) { if (-not (Get-Process UnrealEditor -ErrorAction SilentlyContinue)) { return 'Unreal closed' }; Start-Sleep 2 }
    throw 'Unreal still open after 2 min (a dialog may be waiting in it)'
}
function Do-OpenUnreal {
    $ws = Need-Workspace
    $up = @(Get-ChildItem -LiteralPath $ws -Directory | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter *.uproject -File -ErrorAction SilentlyContinue } | Select-Object -First 1)
    if (-not $up.Count) { throw 'no .uproject found in the workspace' }
    $eng = Local-Setting 'engine.txt'; if (-not $eng) { throw 'no engine: put its folder in _run\engine.txt' }
    $exe = Join-Path $eng 'Engine\Binaries\Win64\UnrealEditor.exe'
    if (-not (Test-Path -LiteralPath $exe)) { throw ('no editor at ' + $exe) }
    Start-Process -FilePath $exe -ArgumentList ('"' + $up[0].FullName + '"')
    return ('Unreal opening ' + $up[0].Name + ' (takes a few minutes)')
}
function Do-Link {
    if (Get-Process UnrealEditor -ErrorAction SilentlyContinue) { throw 'Unreal is open (close-unreal first)' }
    $eng = Local-Setting 'engine.txt'
    $o = @(cmd /c "`"$RepoDir\ue\install.cmd`" `"$eng`"" 2>&1 | ForEach-Object { [string]$_ })
    if (-not ($o -match '^OK installed')) { throw ((@(Select-String -Path "$RepoDir\ue\install.log" -Pattern ': error ' | Select-Object -First 12 | ForEach-Object { $_.Line }) + @($o | Select-Object -Last 3)) -join ' || ') }
    return ($o | Where-Object { $_ -match '^OK installed' } | Select-Object -First 1)
}
# one dv command with no keyboard (stdin closed: a question gets "no answer") and a time limit: the probe
# never waits on a prompt. Output lines; the dv process this started is stopped at the limit.
function Run-DvTimed([string[]]$a, [int]$sec = 30) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $dvExe = @(Get-Command dv -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1)
    $psi.FileName = $(if ($dvExe.Count) { $dvExe[0].Source } else { 'dv' })
    $psi.Arguments = (@($a | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' ')
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.RedirectStandardInput = $true
    $psi.WorkingDirectory = (Get-Location).Path
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.StandardInput.Close()
    $o = $p.StandardOutput.ReadToEndAsync(); $e = $p.StandardError.ReadToEndAsync()
    $done = $p.WaitForExit($sec * 1000)
    if (-not $done) { try { $p.Kill() } catch {}; $p.WaitForExit(5000) | Out-Null }
    $lines = @(((@($o.Result, $e.Result) | Where-Object { $_ }) -join "`n") -split "`r?`n")
    if (-not $done) { $lines += ('(no answer after ' + $sec + ' s: stopped)') } else { $lines += ('(exit ' + $p.ExitCode + ')') }
    return ,$lines
}
function Do-Probe {
    $ws = Need-Workspace
    $out = Join-Path $RepoDir 'tests\probe-dv.log'
    [System.IO.File]::WriteAllText($out, '')
    Push-Location $ws
    $n = 0
    try {
        foreach ($a in @(@('merge', '-l'), @('merge', '--help'), @('branch', '--help'), @('lock', '--help'), @('lock'), @('log', '--help'), @('show', 'dv.commit.184', '--color', 'never'), @('log', '-n', '12', '--date', 'iso'))) {
            $l = @('==== dv ' + ($a -join ' ')) + @(Run-DvTimed $a 30 | Select-Object -First 80)
            [System.IO.File]::AppendAllLines($out, [string[]]$l); $n += $l.Count
        }
    } finally { Pop-Location }
    return ([string]$n + ' lines to tests\probe-dv.log')
}
# where the time goes: dvcl's own TIMING lines and the duration of each dv call, from the workspace's dvcl log
function Do-Timings {
    $ws = Need-Workspace; $f = Join-Path $ws '.dvcl\dvcl.log'
    if (-not (Test-Path -LiteralPath $f)) { throw 'no dvcl log in the workspace' }
    $lines = @(Get-Content -LiteralPath $f -Tail 6000 | Where-Object { $_ -match 'TIMING |  exit=\S+\s+\d+ms  dv |==== dvcl |RUN dv |online|offline' })
    [System.IO.File]::WriteAllLines((Join-Path $RepoDir 'tests\timings.log'), [string[]]$lines)
    # per dv command: count, median, max (ms)
    $by = @{}
    foreach ($l in $lines) { if ($l -match 'exit=\S+\s+(\d+)ms  dv (\S+)') { $k = $Matches[2]; if (-not $by.ContainsKey($k)) { $by[$k] = New-Object System.Collections.Generic.List[int] }; $by[$k].Add([int]$Matches[1]) } }
    $sum = foreach ($k in $by.Keys) { $v = @($by[$k] | Sort-Object); 'dv ' + $k + ' x' + $v.Count + ' median ' + $v[[int]($v.Count / 2)] + 'ms max ' + $v[-1] + 'ms' }
    return ((@($sum) | Sort-Object) -join ' ; ')
}
function Do-Publish {
    $words = Local-Setting 'private-words.txt'; if (-not $words) { throw 'no _run\private-words.txt: release refused' }
    $ver = ([string](Get-Content -LiteralPath "$RepoDir\VERSION" -TotalCount 1)).Trim()
    $tag = 'v' + $ver
    Push-Location $RepoDir
    try {
        Remove-Item -LiteralPath VERSION.new, VERSION.tmp -Force -ErrorAction SilentlyContinue
        $tagAt = (@(git rev-list -n 1 $tag 2>$null) -join '').Trim()
        if ($tagAt) {
            # a release that stopped at the push (network): main and the tag are ready, only the push is left
            $cur = ([string](git rev-parse --abbrev-ref HEAD)).Trim()
            if ($cur -ne 'main' -or $tagAt -ne ([string](git rev-parse HEAD)).Trim()) { throw ('tag ' + $tag + ' exists already: bump VERSION') }
        } else {
            $msg = Local-Setting 'release-message.txt'; if (-not $msg) { throw 'no _run\release-message.txt: release refused' }
            # work pushed to a branch (push-branch): main moves to it, fast-forward only, and the release is made on main
            $cur = ([string](git rev-parse --abbrev-ref HEAD)).Trim()
            if ($cur -ne 'main') {
                # main moves to this commit (only if that is a fast-forward), then main is checked out: same
                # commit, so changes not committed yet stay in the folder and go into the release commit
                git merge-base --is-ancestor main HEAD 2>&1 | Out-Null
                if ($LASTEXITCODE) { throw ('main cannot fast-forward to ' + $cur + ': not released') }
                git branch -f main HEAD 2>&1 | Out-Null; if ($LASTEXITCODE) { throw 'moving main failed' }
                git checkout -q main 2>&1 | Out-Null; if ($LASTEXITCODE) { throw ('checkout main failed (on ' + $cur + ')') }
            }
            git add -A 2>&1 | Out-Null
            $h = @(git diff --cached -U0 | Select-String -Pattern ('^\+.*(' + $words + ')'))
            if ($h.Count) { git reset -q 2>&1 | Out-Null; throw ([string]$h.Count + ' staged line(s) hold a private word: not committed') }
            # everything main gets since the last release, committed on a branch included
            $prevTag = (@(git describe --tags --abbrev=0 2>$null) -join '').Trim()
            if ($prevTag) { $h2 = @(git diff $prevTag -U0 | Select-String -Pattern ('^\+.*(' + $words + ')')); if ($h2.Count) { throw ([string]$h2.Count + ' line(s) since ' + $prevTag + ' hold a private word: not released') } }
            if (git diff --cached --name-only) { git commit -q -m $msg; if ($LASTEXITCODE) { throw 'commit failed' } }
            elseif ($prevTag -and -not (git diff $prevTag --name-only)) { throw 'nothing new since the last release' }
            git tag $tag; if ($LASTEXITCODE) { throw ('tag ' + $tag + ' failed') }
        }
        $po = @(git push origin main --tags 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE) {
            Start-Sleep 10; $po = @(git push origin main --tags 2>&1 | ForEach-Object { [string]$_ })
            if ($LASTEXITCODE) { throw ('push failed, ' + $tag + ' is ready here (publish again later: it only pushes): ' + ((@($po) | Select-Object -Last 2) -join ' | ')) }
        }
        Remove-Item -LiteralPath (Join-Path $RunDir 'release-message.txt') -Force -ErrorAction SilentlyContinue
        return ('released ' + $tag + ' ' + (git rev-parse --short HEAD))
    } finally { Pop-Location }
}
function Do-FixFoldersDry {
    $ws = Need-Workspace
    Push-Location $ws
    try { $o = @(cmd /c "`"$RepoDir\dvcl.cmd`" fix-folders --dry" 2>&1 | ForEach-Object { [string]$_ }) } finally { Pop-Location }
    [System.IO.File]::WriteAllLines((Join-Path $RepoDir 'tests\fix-folders.log'), [string[]]$o)
    if ($LASTEXITCODE) { throw ('exit ' + $LASTEXITCODE + ': ' + ((@($o) | Select-Object -Last 3) -join ' | ')) }
    return ([string]@($o | Where-Object { $_ -like 'Would change*' }).Count + ' changelist(s) with folder entries, see tests\fix-folders.log')
}
function Do-PushBranch {
    $words = Local-Setting 'private-words.txt'; if (-not $words) { throw 'no _run\private-words.txt: refused' }
    $br = Local-Setting 'branch.txt'; if ($br -notmatch '^[a-z0-9][a-z0-9._-]{1,40}$' -or $br -eq 'main') { throw 'no branch in _run\branch.txt (never main)' }
    $msg = Local-Setting 'commit-message.txt'; if (-not $msg) { throw 'no _run\commit-message.txt' }
    Push-Location $RepoDir
    try {
        git checkout -q -B $br 2>&1 | Out-Null; if ($LASTEXITCODE) { throw ('checkout ' + $br + ' failed') }
        git add -A 2>&1 | Out-Null
        $h = @(git diff --cached -U0 | Select-String -Pattern ('^\+.*(' + $words + ')'))
        if ($h.Count) { git reset -q 2>&1 | Out-Null; throw ([string]$h.Count + ' staged line(s) hold a private word: not committed') }
        if (git diff --cached --name-only) { git commit -q -m $msg; if ($LASTEXITCODE) { throw 'commit failed' } }
        $po = @(git push -u origin $br 2>&1 | ForEach-Object { [string]$_ })
        if ($LASTEXITCODE) { Start-Sleep 5; $po = @(git push -u origin $br 2>&1 | ForEach-Object { [string]$_ }); if ($LASTEXITCODE) { throw ('push failed: ' + ((@($po) | Select-Object -Last 3) -join ' | ')) } }
        Remove-Item -LiteralPath (Join-Path $RunDir 'commit-message.txt') -Force -ErrorAction SilentlyContinue
        return ('pushed ' + $br + ' ' + (git rev-parse --short HEAD))
    } finally { Pop-Location }
}
# every check of 'full' but the dvcl window is left open (the PC is in use)
function Run-Checks {
    $ok = (Step 'selftest' { Do-Selftest }); if ($ok) { $ok = (Step 'args' { Do-Args }) }; if ($ok) { $ok = (Step 'check-dv' { Do-CheckDv }) }
    if ($ok) { $ok = (Step 'selection' { Do-Selection }) }; if ($ok) { $ok = (Step 'run-all' { Do-RunAll }) }
    return $ok
}
function Run-Full {
    $ok = (Step 'selftest' { Do-Selftest }); if ($ok) { $ok = (Step 'args' { Do-Args }) }; if ($ok) { $ok = (Step 'check-dv' { Do-CheckDv }) }
    if ($ok) { [void](Step 'close-window' { Stop-Window }); $ok = (Step 'selection' { Do-Selection }) }; if ($ok) { $ok = (Step 'run-all' { Do-RunAll }) }
    return $ok
}

$actions = @{
    'test'         = { if ((Step 'selftest' { Do-Selftest }) -and (Step 'check-ignore' { Do-CheckIgnore })) { [void](Step 'restart' { Do-Restart }) } }
    'full'         = { [void](Run-Full); [void](Step 'restart' { Do-Restart }) }
    'checks'       = { [void](Run-Checks) }
    'close-unreal' = { [void](Step 'close-unreal' { Do-CloseUnreal }) }
    'open-unreal'  = { [void](Step 'open-unreal' { Do-OpenUnreal }) }
    'link'         = { $was = [bool](Get-Process UnrealEditor -ErrorAction SilentlyContinue)
                       if (Step 'close-unreal' { Do-CloseUnreal }) { [void](Step 'link' { Do-Link }); if ($was) { [void](Step 'open-unreal' { Do-OpenUnreal }) } } }
    'restart'      = { [void](Step 'restart' { Do-Restart }) }
    'probe'        = { [void](Step 'probe' { Do-Probe }) }
    'timings'      = { [void](Step 'timings' { Do-Timings }) }
    'bench'        = { [void](Step 'bench' { $ws = Need-Workspace; $o = Join-Path $RepoDir 'tests\bench.log'; & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $RepoDir 'tools\bench.ps1') $ws $o 2>&1 | Out-Null; if (-not (Test-Path -LiteralPath $o)) { throw 'bench wrote nothing' }; (Get-Content -LiteralPath $o | Select-Object -First 3) -join ' ; ' }) }
    'selftest'     = { [void](Step 'selftest' { Do-Selftest }) }
    'fix-folders-dry' = { [void](Step 'fix-folders-dry' { Do-FixFoldersDry }) }
    'push-branch'  = { if (Step 'selftest' { Do-Selftest }) { [void](Step 'push-branch' { Do-PushBranch }) } }
    'publish'      = { if (Step 'selftest' { Do-Selftest }) { [void](Step 'publish' { Do-Publish }) } }
    'release'      = { if (Run-Full) { [void](Step 'publish' { Do-Publish }) }; [void](Step 'restart' { Do-Restart }) }
}
