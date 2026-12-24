# tools\job.ps1 <action> - one action of tools\watch-actions.ps1 run as a PC Runner job (no window, no keyboard).
# Same results as the dev watcher: _run\done.txt, _run\digest.txt (one STEP line per step with DURATION_S) and
# _run\watch.log. The digest is printed last, so the job's tail shows it. Exit code 0 = every step OK.
param([string]$Action = 'selftest')
$RepoDir = Split-Path -Parent $PSScriptRoot
$RunDir = Join-Path $RepoDir '_run'
New-Item -ItemType Directory -Force $RunDir | Out-Null
$script:Digest = New-Object System.Collections.Generic.List[string]
$a = $Action.Trim().ToLower()
$t0 = Get-Date
Set-Content -LiteralPath (Join-Path $RunDir 'done.txt') -Value ("$a running " + (Get-Date -Format s))
$actions = @{}
try { . (Join-Path $PSScriptRoot 'watch-actions.ps1') } catch { $script:Digest.Add('STEP load FAIL DURATION_S 0 :: ' + $_.Exception.Message) }
if ($actions.ContainsKey($a)) {
    & $actions[$a] *>&1 | Tee-Object -FilePath (Join-Path $RunDir 'watch.log') | Out-Null
    $res = $(if (@($script:Digest | Where-Object { $_ -match '^STEP \S+ FAIL ' }).Count) { 'FAIL' } else { 'OK' })
} else { $res = 'refused' }
$script:Digest.Insert(0, ('ACTION {0} {1} DURATION_S {2} {3}' -f $a, $res, [int]((Get-Date) - $t0).TotalSeconds, (Get-Date -Format s)))
[System.IO.File]::WriteAllLines((Join-Path $RunDir 'digest.txt'), [string[]]$script:Digest)
Set-Content -LiteralPath (Join-Path $RunDir 'done.txt') -Value ("$a $res " + (Get-Date -Format s))
foreach ($l in $script:Digest) { Write-Output $l.Substring(0, [Math]::Min(300, $l.Length)) }
if ($res -ne 'OK') { exit 1 }
exit 0
