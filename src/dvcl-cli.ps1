# dvcl-cli.ps1 - command-line front end (run through dvcl.cmd). GUI: dvcl-gui.cmd
# Works on the Diversion workspace that contains the current directory.
# No param block on purpose: args like "-y" stay in $args.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'DvclCore.ps1')

function Show-List($pending) {
    $set = Pending-Set $pending
    $shmap = Map-Shelves @(@(Get-LocalShelves) + @(Read-DvShelfCache))
    foreach ($name in (@('default') + @($script:CLs | ForEach-Object { $_.name }))) {
        $items = Get-CLItems $pending $name
        $d = ''; $stale = @(); $num = ''
        if ($name -ne 'default') { $c = Find-CL $name; $cb = $(if ($c.branch) { [string]$c.branch } else { [string]$script:Branch }); $num = 'CL' + $c.id + ' ' + $(if ($cb) { '[' + $cb + '] ' } else { '' }); if ($c.desc) { $d = '  "' + $c.desc + '"' }; $stale = Stale-Of $pending $c $set }
        $s = ''; if ($stale.Count -gt 0) { $s = '  +' + $stale.Count + ' not pending' }
        Say ("== " + $num + $name + $d + "  (" + $items.Count + ")" + $s) 'Cyan'
        foreach ($p in $items) { Say ("   #{0,-4} {1}  {2}" -f $p.Index, (Kind-Letter $p.Kind), $p.Path) }
        foreach ($f in $stale) { Say ("   -     .  " + $f + "   (not pending)") 'DarkGray' }
        if ($shmap.ContainsKey($name.ToLowerInvariant())) { foreach ($sh in $shmap[$name.ToLowerInvariant()]) { Say ("   shelved " + $(if ($sh.Local) { $sh.Id + '  (local, ' + $sh.Count + ' files)' } else { $sh.Name + '  (Diversion)' })) 'DarkYellow' } }
    }
}

function Confirm-Or-Exit([string]$q, [bool]$yes) {
    if ($yes) { return }
    # run from a script (no one to answer): stop with an error, a script must see that nothing was done
    $noConsole = $false; try { $noConsole = [Console]::IsInputRedirected } catch {}
    if ($noConsole) { Write-Host ("ERROR: " + $q + " needs an answer: add -y (run without a console). Nothing was done.") -ForegroundColor Red; exit 2 }
    $a = Read-Host ($q + " [y/N]")
    if ($a -notmatch '^(y|yes|o|oui)$') { Say "Cancelled: nothing was done." 'Yellow'; exit 2 }
}

function Show-Help {
@"
dvcl - changelists for Diversion  (window: dvcl-gui)
Run inside a Diversion workspace (any subfolder).

  dvcl                          list pending files grouped by changelist (#numbers used below)
  <cl> = changelist name or number (dvcl submit 12)
  dvcl new <cl> [description]   create a changelist
  dvcl desc <cl> <description>  set / change its description
  dvcl add <cl> <spec...>       move files into <cl> (creates <cl> if missing). Through a folder or a
                                wildcard only unassigned files are taken (--take: also other changelists')
  dvcl remove <spec...>         move files back to default
  dvcl delete <cl>              delete <cl> (its files go back to default)
  dvcl submit <cl> [<cl2>...] [-y]         commit ONLY <cl>'s files with its description, then close it;
                                          several: online once, one commit each in the order given
  dvcl submit default "msg"     commit the unassigned files
  dvcl submit-files @list @msg  commit exactly these files (one path per line) with this message (used by Unreal)
  dvcl revert-files <file...>   discard these files' changes, whatever their changelist (used by Unreal)
  dvcl revert <cl> [-y]         discard <cl>'s local changes (your versions copied to .dvcl\revert-backup)
  dvcl shelve <cl>              Diversion shelf of <cl>'s files, workspace untouched
  dvcl shelves                  list shelves and their files
  dvcl unshelve <shelf> [<cl>]  apply one (kept) into <cl> (default: the shelf's changelist)
  (revert / shelve / unshelve need Diversion sync: on for that command only, then off again)
  dvcl get                      get latest: pull the branch's new commits into the workspace. Files you
                                changed that the branch changed too: it stops and lists them, then
  dvcl get --take-incoming      the branch's version of each (yours copied to .dvcl\get-backup first)
  dvcl get --keep-mine [@list]  yours of each (or only of the files in @list, the branch's for the rest)
  dvcl branches                 list branches (current first); changelists remember their branch
  dvcl branch new <name>        create a branch from the current branch's head (workspace stays put); warns
                                when the name breaks the workspace's rule (.dvcl\branch-rule.txt: a regex)
  dvcl branch switch <name>     switch the workspace (refused with pending files; --take brings them along)
  dvcl branch delete <name>     delete a merged branch (refused while a workspace or a changelist is on it;
                                --force: also when not merged)
  dvcl merge <branch> [--into <b>] [--delete]  merge a branch (into the current one by default; job001-try002
                                into job001 when that branch exists); --delete: delete it once merged;
                                conflicts in the Diversion app
  dvcl merge-preview <branch>   open Diversion's merge preview in the browser
  dvcl workspaces [-v]          your workspaces of this repository: branch, commit, how far behind, pending
                                files per changelist (the others' from the shared folder); -v: the files
  dvcl workspaces name <ws> <name>  the name shown for a workspace (- : as in Diversion)
  dvcl share [<folder>|off]     the folder synced between your computers (Google Drive, OneDrive, Dropbox,
                                a network share) where each dvcl keeps its workspace's card; off: stop
  dvcl sync on|off              go online (resume sync) / offline (pause sync). Offline, dvcl finds
                                your changes by scanning the folder; shelve makes a local copy
  dvcl safety on|off            stay offline (default on): sync is on only during an action, never left
                                on; a dvcl that stopped while online is undone by the next dvcl
  dvcl shelf delete <shelf>     delete a shelf (local or Diversion)
  dvcl record                   refresh the offline record from Diversion (online for this only)
  dvcl shelve-files <cl> [@list]    shelve these pending files of <cl> (Unreal's Shelve)
  dvcl unshelve-files <cl> [@list]  apply these shelved files of <cl>, newest shelf first
  dvcl delete-shelved <cl> [@list]  delete <cl>'s shelves holding these files (whole shelves)
  dvcl clean [cl]               remove entries that are no longer pending (all changelists or one)
  dvcl fix-folders [cl] [--dry] turn folder entries (older dvcl) into their pending files
  dvcl recover                  restore changelist entries dropped by dvcl 0.2.x (from the log)
  dvcl history <file>           last 50 commits touching <file>
  dvcl lock <file...>           lock files (others cannot submit them)   dvcl unlock <file...>
  dvcl locks                    list locks
  dvcl folder on|off <folder>   download / stop downloading a folder on this PC (no pending files allowed)
  dvcl report                   copy the last 200 log lines to the clipboard
  dvcl selftest                 offline test of parser / matcher / store (no dv calls)
  dvcl args <anything>          show the arguments as dvcl receives them (script / shell quoting check)

  spec = #number or range from the listing (4, 5-9), a file, a folder, or a wildcard
         (Content/Maps/*). Paths may omit the top folder (MyGame/).
         Changelists hold files only: a folder or a wildcard is turned into its pending files.
  dvcl <command> --help         this help
"@ | Write-Host
}

# ---------------------------------------------------------------- selftest (offline)
function Run-SelfTest {
    $sample = @(
        'In repo MyGame dv.repo.x', 'On branch main dv.branch.1', 'Cloud workspace is over commit dv.commit.43',
        'Total modified paths: 14 (12 files)',
        'New:',
        "`t MyGame/Content/Props/crate",
        "`t MyGame/Content/Props/crate/SM_Crate.uasset",
        "`t MyGame/Content/__ExternalActors__/Maps/World/B/A3",
        'Modified:',
        "`t MyGame/Content/Maps/Town/Town_Pack.uasset",
        "`t MyGame/Content/Maps/Town/Town.umap",
        "`t MyGame/Content/__ExternalActors__/Maps/World/1/AR/HIK.uasset",
        'Deleted:',
        "`t MyGame/Content/Old/Gone.uasset",
        'Renamed:',
        "`t MyGame/Content/A.uasset -> MyGame/Content/B.uasset",
        ''
    )
    $script:ok = 0; $script:ko = 0
    $script:CheckOutOfDate = $false   # tested on its own below (it asks dv)
    $script:ShareOff = $true          # no test writes a card into the user's shared folder
    function T([string]$name, [bool]$cond, [string]$detail = '') {
        if ($cond) { Write-Host ("PASS  " + $name) -ForegroundColor Green; $script:ok++ } else { Write-Host ("FAIL  " + $name + $(if ($detail) { '  :: ' + $detail } else { '' })) -ForegroundColor Red; $script:ko++ }
    }
    $script:Root = 'C:\FakeRepo'
    $script:Log  = $null
    $script:Db   = Join-Path $env:TEMP ("dvcl_selftest_" + [guid]::NewGuid().ToString('N') + ".json")
    try {
        $p = Parse-Status $sample
        T "parse: 8 entries" ($p.Count -eq 8)
        T "parse: 3 New" (@($p | Where-Object { $_.Kind -eq 'New' }).Count -eq 3)
        T "parse: 3 Modified" (@($p | Where-Object { $_.Kind -eq 'Modified' }).Count -eq 3)
        T "parse: tab+space prefix stripped" ($p[0].Path -eq 'MyGame/Content/Props/crate')
        T "parse: rename keeps old + new" ($p[7].Old -eq 'MyGame/Content/A.uasset' -and $p[7].Path -eq 'MyGame/Content/B.uasset')
        T "parse: indexes 1..8" ($p[0].Index -eq 1 -and $p[7].Index -eq 8)
        T "match: folder without the top folder" ((Select-Pending $p @('Content/Props/crate')).Count -eq 2)
        T "match: wildcard" ((Select-Pending $p @('Content/__ExternalActors__/*')).Count -eq 2)
        T "match: range 4-6" ((Select-Pending $p @('4-6')).Count -eq 3)
        T "match: absolute Windows path" ((Select-Pending $p @('C:\FakeRepo\MyGame\Content\Old\Gone.uasset')).Count -eq 1)
        T "match: no partial-name folder match" ((Select-Pending $p @('Content/Props/cra')).Count -eq 0)
        $dp = [string[]]@('MyGame/Content/Maps/Town.umap', 'MyGame/Content/Props/', 'MyGame/Content/Props/Crate.uasset', 'MyGame/MyGame.uproject', 'README.md')
        [Array]::Sort($dp, [StringComparer]::Ordinal)
        $c0 = Get-DepotChildren $dp ''
        T "depot: root has 1 folder + 1 file" ($c0.Dirs.Count -eq 1 -and $c0.Files.Count -eq 1)
        $c1 = Get-DepotChildren $dp 'MyGame/Content'
        T "depot: Content has Maps + Props" ($c1.Dirs.Count -eq 2 -and $c1.Files.Count -eq 0)
        $c2 = Get-DepotChildren $dp 'MyGame/Content/Props'
        T "depot: Props has 1 file" ($c2.Files.Count -eq 1 -and $c2.Files[0] -eq 'Crate.uasset')
        $dl = Parse-DepotLines @('Will list contents for current workspace revision', '(F) .dvignore 867B -rw-r--r--', '(D) MyGame drwxrwxrwx', '(D) MyGame/My Maps drwxrwxrwx', '(F) MyGame/My Maps/Town 01.umap 2.0MB -rw-r--r--', '(F) MyGame/MyGame.uproject 1.1kB -rw-r--r--')
        T "dv ls: 5 entries, header skipped" ($dl.Count -eq 5)
        T "dv ls: path with spaces" ($dl -contains 'MyGame/My Maps/Town 01.umap')
        $c3 = Get-DepotChildren $dl 'MyGame'
        T "dv ls: MyGame = 1 folder + 1 file" ($c3.Dirs.Count -eq 1 -and $c3.Files.Count -eq 1 -and $c3.Dirs[0] -eq 'My Maps')
        T "commit list: rename gives 2 paths" ((Files-For-Commit @($p[7])).Count -eq 2)
        $big = @(1..900 | ForEach-Object { [pscustomobject]@{ Path = ('Game/Content/Very/Long/Folder/Name/For/Testing/Asset_' + $_ + '.uasset'); Kind = 'M'; Old = $null } })
        $big += [pscustomobject]@{ Path = 'Game/new.txt'; Kind = 'R'; Old = 'Game/old.txt' }
        $pl = Commit-Plan $big $null
        $flat = @($pl.Batches | ForEach-Object { $_.Files }); $lens = @($pl.Batches | ForEach-Object { ($_.Files | ForEach-Object { $_.Length + 3 } | Measure-Object -Sum).Sum })
        T "big submit: split under the command-line limit, nothing lost, rename kept whole" (-not $pl.All -and @($pl.Batches).Count -ge 3 -and $flat.Count -eq 902 -and @($lens | Where-Object { $_ -gt 24000 }).Count -eq 0 -and @($pl.Batches | Where-Object { $_.Files -contains 'Game/old.txt' -and $_.Files -contains 'Game/new.txt' }).Count -eq 1)
        T "big submit: all pending files = one dv commit -a" ((Commit-Plan $big $big).All -and -not (Commit-Plan @($big | Select-Object -First 5) $big).All)
        $cl = @(Split-CmdLine 'desc silo_work Silo pass 2 (Sam): scan - tower, cornice; (LiDAR mirrors LAS Y). Config: on')
        T "args: unquoted text with ( ) : ; , - kept" ($cl.Count -eq 16 -and $cl[0] -eq 'desc' -and (($cl | Select-Object -Skip 2) -join ' ') -eq 'Silo pass 2 (Sam): scan - tower, cornice; (LiDAR mirrors LAS Y). Config: on')
        $cq = @(Split-CmdLine 'submit default "Silo pass 3 (Sam, photos): roof + lantern & dock, ""quoted""" -y')
        T "args: quoted text with & , quotes; -y separate" ($cq.Count -eq 4 -and $cq[2] -eq 'Silo pass 3 (Sam, photos): roof + lantern & dock, "quoted"' -and $cq[3] -eq '-y')
        $qa = @('plain', 'with space', 'D:\x y\', 'say "hi"', 'a\\"b', '', 'tab	in')
        $qr = @(Split-CmdLine ((@($qa | ForEach-Object { Quote-Arg $_ })) -join ' '))
        T "args: quoted for a pumped run, split back the same" ($qr.Count -eq $qa.Count -and (@(0..($qa.Count - 1) | Where-Object { $qr[$_] -cne $qa[$_] })).Count -eq 0)
        $cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $pe = Invoke-Pumped $cmdExe @('/c', 'echo', 'pumped') $env:TEMP; $px = Invoke-Pumped $cmdExe @('/c', 'exit', '3') $env:TEMP
        T "pumped run: output and exit code" (@($pe.Lines).Count -eq 1 -and $pe.Lines[0] -eq 'pumped' -and $pe.Code -eq 0 -and $px.Code -eq 3)
        # a program it started keeps the output open (Diversion's agent does): the run ends all the same
        $psw = [Diagnostics.Stopwatch]::StartNew(); $ph = Invoke-Pumped $cmdExe @('/c', 'echo held& start /b waitfor /t 9 dvclselftest') $env:TEMP; $pt = $psw.ElapsedMilliseconds
        $psw.Restart(); $pl = Invoke-Pumped $cmdExe @('/c', 'ping -n 12 127.0.0.1') $env:TEMP 2; $pt2 = $psw.ElapsedMilliseconds
        T "pumped run: ends when the program has ended, whatever it left running; stopped at its time limit" ($pt -lt 7000 -and @($ph.Lines)[0] -like 'held*' -and $pl.Code -eq 124 -and $pt2 -lt 9000) ("held $pt ms '" + @($ph.Lines)[0] + "' limit $pt2 ms code " + $pl.Code)
        $cb = @(Split-CmdLine 'a "D:\x y\\" b\"c')
        T "args: Windows backslash rules" ($cb[1] -eq 'D:\x y\' -and $cb[2] -eq 'b"c')
        $fr = Finish-Dv @('status') (@('Sync in progress {{spinner}}') + $sample) 0 $true $false 5
        T "dv output: sync progress detected and filtered" ($fr.SyncBusy -and $fr.Lines.Count -eq $sample.Count)
        $fu = Finish-Dv @('status') @('  Compressing Game/Content/T_Big_Normal.uasset', 'On branch main') 0 $true $false 5
        $fi = Finish-Dv @('status') @('Recently synced 3 files', 'On branch main') 0 $true $false 5
        $pb = Parse-Branches @('branch main (dv.branch.1)', 'commit dv.commit.173', '* branch rural (dv.branch.9)', 'branch main (dv.branch.1)')
        T "branches: dv branch output parsed (names once, current mark ignored)" ($pb.Count -eq 2 -and $pb[0] -eq 'main' -and $pb[1] -eq 'rural') ((@($pb) -join ','))
        $gl = @('commit dv.commit.12 (dv.branch.3)', 'Author: s', 'Date: 2026-11-21T10:00:00Z', '', '    rural work', 'commit dv.commit.11 (dv.branch.1)', 'Author: s', 'Date: 2026-11-21T09:00:00Z', '', '    main fix', 'commit dv.commit.10 (dv.branch.3)', 'Author: s', '', '    rural start', 'commit dv.commit.9 (dv.branch.1)', 'Author: s', '', '    base')
        $g = Graph-Data $gl (Parse-BranchIds @('branch main (dv.branch.1)', 'branch rural (dv.branch.3)')) 'main'
        T "graph: each commit on its branch lane (current = lane 0), a side lane spans its first..last commit" ($g.Rows.Count -eq 4 -and $g.Rows[0].Branch -eq 'rural' -and $g.Rows[0].Lane -eq 1 -and $g.Rows[1].Lane -eq 0 -and $g.Lanes.Count -eq 2 -and $g.Lanes[1].Min -eq 0 -and $g.Lanes[1].Max -eq 2 -and $g.Lanes[0].Max -eq 3) ((@($g.Rows | ForEach-Object { [string]$_.Num + ':' + $_.Branch + ':' + $_.Lane }) -join ','))
        T "dv output: upload still running detected (compressing / uploading), idle lines not" ($fu.Upload -like '*Compressing*' -and -not $fi.Upload)
        $st = Read-Status $fr
        T "status: branch, commit, 8 files, not paused" ($st.Branch -eq 'main' -and $st.Commit -eq 'dv.commit.43' -and $st.Files.Count -eq 8 -and -not $st.Paused -and $st.Syncing)
        T "status: 'paused' header detected" ((Read-Status (Finish-Dv @('status') @('Workspace sync is paused') 0 $true $false 1)).Paused)
        T "status: no wait = --nowait" (((Status-Args $false) -join ' ') -eq 'status --no-limit --nowait' -and ((Status-Args $true) -join ' ') -eq 'status --no-limit')
        T "branch head from dv show" ((Read-HeadCommit @('Branch main dv.branch.1', 'commit dv.commit.57', 'Author: x', 'parent dv.commit.56')) -eq 'dv.commit.57')
        Load-Db
        [void](New-CL 'one' 'single file')
        Move-ToCL 'one' @($p[7])
        [void](New-CL 'empty' '')
        Load-Db
        T "store: 2 changelists reloaded" ($script:CLs.Count -eq 2)
        T "store: single-file list stays a list" ((Find-CL 'one').files.Count -eq 1)
        T "store: empty list reloads empty" ((Find-CL 'empty').files.Count -eq 0)
        $script:Branch = 'rural'; [void](New-CL 'jobcl' 'job'); $script:Branch = ''; Load-Db
        T "branches: a changelist remembers the branch it was made on" ((Find-CL 'jobcl').branch -eq 'rural')
        T "branches: its submit refused on another branch, fine on its own (old changelists: no branch, never refused)" ((ClBranch-Problem (Find-CL 'jobcl') 'main') -like "*made on branch 'rural'*" -and (ClBranch-Problem (Find-CL 'jobcl') 'rural') -eq '' -and (ClBranch-Problem (Find-CL 'one') 'main') -eq '')
        Remove-CL 'jobcl'
        T "numbers: #1, #2 kept on reload, found by number" ((Find-CL 'one').id -eq 1 -and (Find-CL 'empty').id -eq 2 -and (Find-CL '#2').name -eq 'empty' -and (Find-CL '1').name -eq 'one' -and (Find-CL 'CL2').name -eq 'empty')
        T "owner lookup (case-insensitive)" ((Owner-Of 'MYGAME/content/b.uasset').name -eq 'one')
        T "items of 'one'" ((Get-CLItems $p 'one').Count -eq 1)
        T "items of default" ((Get-CLItems $p 'default').Count -eq 7)
        Move-ToCL 'default' @($p[7])
        T "move back to default" ((Find-CL 'one').files.Count -eq 0)
        Move-ToCL 'one' @($p[7])
        $notB = @($p | Where-Object { $_.Path -ne 'MyGame/Content/B.uasset' })
        T "stale: entry kept, listed as not pending" ((Find-CL 'one').files.Count -eq 1 -and (Stale-Of $notB (Find-CL 'one')).Count -eq 1)
        T "stale: empty pending list (sync paused) drops nothing" ((Stale-Of @() (Find-CL 'one')).Count -eq 1 -and (Find-CL 'one').files.Count -eq 1)
        $threw = $false; try { [void](Clean-Stale @() '' $true) } catch { $threw = $true }
        T "clean refused while sync paused" ($threw -and (Find-CL 'one').files.Count -eq 1)
        $n = Clean-Stale $notB 'one' $false
        T "clean drops not-pending entries" ($n -eq 1 -and (Find-CL 'one').files.Count -eq 0)
        $log = @('[2026-11-10 08:23:02] prune one : MyGame/Content/B.uasset', '[2026-11-10 08:23:02] prune gone : MyGame/Content/Never.uasset', '[2026-11-10 08:23:02] prune lost : MyGame/Content/Maps/Town/Town.umap', '[2026-11-10 08:23:03] > unrelated line')
        $n = Recover-Pruned $p $log
        T "recover: pending entries restored, missing skipped" ($n -eq 2 -and (Find-CL 'one').files.Count -eq 1 -and (Find-CL 'lost').files.Count -eq 1 -and $null -eq (Find-CL 'gone'))
        T "recover: owned paths not duplicated" ((Recover-Pruned $p $log) -eq 0)
        Remove-CL 'lost'
        Detach 'MyGame/Content/B.uasset'
        Remove-CL 'empty'
        T "delete changelist" ($null -eq (Find-CL 'empty'))
        $lg = @(Parse-Log @('commit dv.commit.52 (HEAD -> main)', 'Author: Sam <s@x.y>', 'Date:   2026-11-10T10:00:00Z', '', '    station roof', '    second line', 'commit dv.commit.51', 'Author: Al', 'Date: 2026-11-09', '', '    fence'))
        T "log: blocks parsed (id, number, author, date, description)" ($lg.Count -eq 2 -and $lg[0].Num -eq 52 -and $lg[0].Author -eq 'Sam' -and $lg[0].Date -like '2026-11-10*' -and $lg[0].Desc -eq "station roof`nsecond line" -and $lg[1].Desc -eq 'fence')
        $lo = @(Parse-Log @('dv.commit.9 fix lights', 'dv.commit.8 - first'))
        $lw = @(Parse-Log @('commit dv.commit.53', 'Author: Sam', '', '    roof', '    ', '    [ws: Town @ PC1]', 'commit dv.commit.52', 'Author: Al', '', '    fence [ws: x] kept'))
        T "log: workspace read from the [ws: ...] line, description without it" ($lw.Count -eq 2 -and $lw[0].Workspace -eq 'Town @ PC1' -and $lw[0].Desc -eq 'roof' -and $lw[1].Workspace -eq '' -and $lw[1].Desc -eq 'fence [ws: x] kept') (($lw | ForEach-Object { $_.Desc + '|' + $_.Workspace }) -join ' / ')
        $wsKeep = $script:WsName; $script:WsName = 'Town @ PC1'
        $tr = Add-WsTrailer "station roof`nsecond line"; $sp = Split-WsTrailer $tr
        $script:WsName = ''; $tr0 = Add-WsTrailer 'plain'; $script:WsName = $wsKeep
        T "submit: description gets this workspace's [ws: ...] line (none when unknown)" ($tr.EndsWith('[ws: Town @ PC1]') -and $sp[0] -eq "station roof`nsecond line" -and $sp[1] -eq 'Town @ PC1' -and $tr0 -eq 'plain')
        $pl = @(Parse-Locks @('No active locks')); $pl2 = @(Parse-Locks @('Locks:', '  Game/Maps/Town.umap  locked by sam (2026-11-28)', '  "Game/My Folder/a.uasset" (al)'))
        T "locks: dv lock lines -> path + who" ($pl.Count -eq 0 -and $pl2.Count -eq 2 -and $pl2[0].Path -eq 'Game/Maps/Town.umap' -and $pl2[0].Who -eq 'sam' -and $pl2[1].Who -eq 'al') (($pl2 | ForEach-Object { $_.Path + '=' + $_.Who }) -join ' | ')
        T "log: one line per commit" ($lo.Count -eq 2 -and $lo[0].Desc -eq 'fix lights' -and $lo[1].Desc -eq 'first' -and $lo[1].Num -eq 8)
        $sf = @(Parse-ShowFiles @('commit dv.commit.52', "`tA new bench", '    M lamp fix', "M`tGame/Content/A.uasset", "A`tGame/B.umap", "R`tGame/old.txt`tGame/new.txt", 'D  Game/C.ini', 'Modified: Game/D.ini'))
        T "show: changed files parsed" ($sf.Count -eq 5 -and $sf[0].Kind -eq 'M' -and $sf[2].Path -eq 'Game/new.txt' -and $sf[3].Kind -eq 'D' -and $sf[4].Path -eq 'Game/D.ini')
        $loc = ([datetime]::new(2026, 11, 12, 8, 35, 0, [DateTimeKind]::Utc)).ToLocalTime().ToString('yyyy-MM-dd HH:mm')
        T "dates: ISO UTC to local, US order to ISO" ((Format-CommitDate '2026-11-12T08:35:02Z') -eq $loc -and (Format-CommitDate '11-12-2026 09:35:02') -eq '2026-11-12 09:35')
        T "numbers never reused" ((New-CL 'again' '').id -gt 2); Remove-CL 'again'
        $threw = $false; try { Check-Name 'default' } catch { $threw = $true }
        T "name 'default' refused" $threw
        T "slug: 'ply file' -> ply_file" ((Slug-Base 'ply file') -eq 'ply_file')
        T "new: spaces become a slug" ((New-CL 'ply file' 'Ply import').name -eq 'ply_file')
        T "new: duplicate slug gets _2" ((New-CL 'ply file' '').name -eq 'ply_file_2')
        # ---- offline mode (real temp folder)
        $tmp = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), 'dvcl_off_' + [guid]::NewGuid().ToString('N'))
        $saveRoot = $script:Root
        try {
            $script:Root = $tmp
            function MkF([string]$rel, [string]$txt) { $f = Full-Path $rel; [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($f)); [System.IO.File]::WriteAllText($f, $txt) }
            [void][System.IO.Directory]::CreateDirectory((Full-Path '.dvcl'))
            [void][System.IO.Directory]::CreateDirectory((Full-Path '.diversion'))
            MkF '.dvignore' "# ue`nSaved/*`nIntermediate/*`n*.tmp`n/artsource`n/art/*`n!/art/keep/`n!/art/more/**`n/lvl/*/*_check.json`n**/gen/`nfo?.log`n"
            MkF 'Game/a/foo.log' 'x'; MkF 'Game/a/fooo.log' 'x'
            MkF 'Game/.gitignore' "Cache/`n"; MkF 'Game/Cache/c.bin' 'x'; MkF 'Game/Sub/artsource/keep.txt' 'x'
            MkF 'Game/Content/A.uasset' 'a1'; MkF 'Game/Content/B.uasset' 'b1'; MkF 'Game/Content/C.uasset' 'c1'
            MkF 'art/top.txt' 'x'; MkF 'art/drop/x.txt' 'x'; MkF 'art/keep/scripts/y.py' 'x'; MkF 'art/more/sub/z.txt' 'x'; MkF 'lvl/a/b_check.json' 'x'; MkF 'lvl/a/b/c_check.json' 'x'; MkF 'Game/x/gen/f.txt' 'x'
            MkF 'Game/Saved/log.txt' 'x'; MkF 'Game/Intermediate/x.obj' 'x'; MkF 'Game/Content/t.tmp' 'x'; MkF 'artsource/big.blend' 'x'
            $sc = Scan-Workspace
            $ps = Scan-WorkspacePs
            $same = ($sc.Count -eq $ps.Count) -and (@($ps.Keys | Where-Object { -not $sc.ContainsKey($_) -or $sc[$_] -ne $ps[$_] }).Count -eq 0)
            $dif = @(@($ps.Keys | Where-Object { -not $sc.ContainsKey($_) -or $sc[$_] -ne $ps[$_] } | ForEach-Object { 'ps:' + $_ + '=' + $ps[$_] }) + @($sc.Keys | Where-Object { -not $ps.ContainsKey($_) } | ForEach-Object { 'native:' + $_ }))
            T "scan: compiled scanner = PowerShell scan (same entries)" ((Ensure-Scanner) -and $same) ("native " + $sc.Count + " / ps " + $ps.Count + " | " + (($dif | Select-Object -First 6) -join ' '))
            T "scan: Saved/* and Intermediate/* hidden at any depth" (-not $sc.ContainsKey('Game/Saved/log.txt') -and -not $sc.ContainsKey('Game/Intermediate/x.obj'))
            T "scan: wildcard, /anchored, nested .gitignore, .diversion" (-not $sc.ContainsKey('Game/Content/t.tmp') -and -not $sc.ContainsKey('artsource') -and $sc.ContainsKey('Game/Sub/artsource/keep.txt') -and -not $sc.ContainsKey('Game/Cache') -and -not $sc.ContainsKey('.diversion'))
            T "scan: name pattern with ? at any depth (fast name test)" (-not $sc.ContainsKey('Game/a/foo.log') -and $sc.ContainsKey('Game/a/fooo.log'))
            T "scan: normal files and folders kept" ($sc.ContainsKey('Game/Content/A.uasset') -and $sc['Game/Content'] -eq 'D')
            T "scan: ! rules bring files back inside a hidden folder, * stays in one folder, ** crosses folders" (-not $sc.ContainsKey('art/top.txt') -and -not $sc.ContainsKey('art/drop') -and $sc.ContainsKey('art/keep/scripts/y.py') -and $sc.ContainsKey('art/more/sub/z.txt') -and $sc['art/more'] -eq 'D' -and -not $sc.ContainsKey('lvl/a/b_check.json') -and $sc.ContainsKey('lvl/a/b/c_check.json') -and -not $sc.ContainsKey('Game/x/gen') -and $sc.ContainsKey('Game/x'))
            $known = @([pscustomobject]@{ Index = 1; Kind = 'Modified'; Path = 'Game/Content/C.uasset'; Old = $null })
            Write-Baseline $known 'dv.commit.1'
            T "offline: no change = only the known pending file" ((@(Get-OfflinePending)).Count -eq 1)
            T "offline record: same commit = no warning, other commit = warning naming both" (-not (Record-Note 'dv.commit.1') -and (Record-Note 'dv.commit.5') -like '*dv.commit.1*dv.commit.5*') (Record-Note 'dv.commit.5')
            $origDv2 = ${function:Invoke-Dv}
            Set-Item function:script:Invoke-Dv { param($a, $q, $b) [pscustomobject]@{ Code = 1; Lines = @("Target of update is already up-to-date run 'dv workspace resume' to enable sync: workspace is paused"); Upload = '' } }
            $glOk = $true; try { Get-Latest } catch { $glOk = $false } finally { Set-Item function:script:Invoke-Dv $origDv2 }
            T "get: already up to date is not a failure" $glOk
            Start-Sleep -Milliseconds 50
            MkF 'Game/Content/A.uasset' 'a2-longer'; Remove-Item -LiteralPath (Full-Path 'Game/Content/B.uasset'); MkF 'Game/Content/New/D.uasset' 'd'
            MkF 'Game/Saved/other.txt' 'ignored'
            $off = Get-OfflinePending
            $k = @{}; foreach ($x in $off) { $k[$x.Path] = $x.Kind }
            $sw0 = Select-WithNewFolders @([pscustomobject]@{ Index = 1; Kind = 'New'; Path = 'Game/Content/New'; Old = $null }) (Path-Set @('Game/Content/New/D.uasset', 'Game/Content/New/zz.uasset', 'Game/Content/A.uasset'))
            $origDv = ${function:Invoke-Dv}
            Set-Item function:script:Invoke-Dv { param($a, $q, $b) if ($a[0] -eq 'workspace') { return [pscustomobject]@{ Code = 0; Lines = @('', 'workspace Town @ PC1 (dv.ws.a1)', '    branch dv.branch.2', '', 'workspace Town @ PC2 (dv.ws.b2)', '    branch dv.branch.1'); Upload = '' } }; [pscustomobject]@{ Code = 0; Lines = @('branch main (dv.branch.1)', 'commit dv.commit.7', '', 'branch job01 (dv.branch.2)', 'commit dv.commit.7'); Upload = '' } }
            $wsKeep2 = $script:WsName; $script:WsName = 'Town @ PC1'
            try { $gb = @(Get-Branches); $br = @(Branch-Rows) } finally { Set-Item function:script:Invoke-Dv $origDv; $script:WsName = $wsKeep2 }
            T "branches: workspaces on each branch, this one marked" ($br.Count -eq 2 -and $br[0].Workspaces -eq 'Town @ PC2' -and $br[1].Workspaces -eq 'Town @ PC1 (this)') (($br | ForEach-Object { [string]$_.Name + '=' + [string]$_.Workspaces }) -join ' | ')
            T "branches: one row per branch (not one row for all)" ($gb.Count -eq 2 -and $gb[1] -eq 'job01' -and $br.Count -eq 2 -and $br[0].Name -eq 'main' -and $br[1].Name -eq 'job01') (($br | ForEach-Object { [string]$_.Name }) -join ' | ')
            T "submit-files: a file inside a new folder (pending as the folder) is submitted alone" (@($sw0).Count -eq 1 -and $sw0[0].Path -eq 'Game/Content/New/D.uasset' -and $sw0[0].Kind -eq 'New') (($sw0 | ForEach-Object { $_.Path }) -join ' ')
            T "offline: modified, deleted, new file (its new folder is not an entry), known pending kept" ($k['Game/Content/A.uasset'] -eq 'Modified' -and $k['Game/Content/B.uasset'] -eq 'Deleted' -and $k['Game/Content/New/D.uasset'] -eq 'New' -and -not $k.ContainsKey('Game/Content/New') -and $k['Game/Content/C.uasset'] -eq 'Modified' -and $off.Count -eq 4) ((@($k.Keys) -join ','))
            T "offline: ignored files never pending" (-not $k.ContainsKey('Game/Saved/other.txt'))
            T "offline: indexes 1..n" ($off[0].Index -eq 1 -and $off[$off.Count - 1].Index -eq $off.Count)
            # ---- changelists hold files only (folder entries of older dvcl, new folders from dv status)
            MkF 'Game/Content/NF/a.uasset' 'a'; MkF 'Game/Content/NF/sub/b.uasset' 'b'; MkF 'Game/Content/NF/x.tmp' 'ignored'
            $ex = Expand-NewFolders @([pscustomobject]@{ Index = 1; Kind = 'New'; Path = 'Game/Content/NF'; Old = $null }, [pscustomobject]@{ Index = 2; Kind = 'Modified'; Path = 'Game/Content/A.uasset'; Old = $null })
            $exP = @($ex | ForEach-Object { $_.Path })
            # a folder listed with its files is not walked, a folder in a walked one is walked with it, empty = gone
            $exL = Expand-NewFolders @([pscustomobject]@{ Index = 1; Kind = 'New'; Path = 'Game/Content/NF'; Old = $null }, [pscustomobject]@{ Index = 2; Kind = 'New'; Path = 'Game/Content/NF/a.uasset'; Old = $null }); $wL = $script:ExpandWalked
            MkF 'Game/Content/EF/keep.tmp' 'ignored only'
            $exN = Expand-NewFolders @([pscustomobject]@{ Index = 1; Kind = 'New'; Path = 'Game/Content/NF'; Old = $null }, [pscustomobject]@{ Index = 2; Kind = 'New'; Path = 'Game/Content/NF/sub'; Old = $null }, [pscustomobject]@{ Index = 3; Kind = 'New'; Path = 'Game/Content/EF'; Old = $null }); $wN = $script:ExpandWalked
            T "status: new folders fast (listed with files = not walked, nested = walked once, nothing kept = gone)" ($exL.Count -eq 1 -and $wL -eq 0 -and $exN.Count -eq 2 -and $wN -eq 2 -and (@($exN | ForEach-Object { $_.Path }) -join ',') -eq 'Game/Content/NF/a.uasset,Game/Content/NF/sub/b.uasset') ('listed ' + $exL.Count + '/' + $wL + ' nested ' + $exN.Count + '/' + $wN + ' ' + (@($exN | ForEach-Object { $_.Path }) -join ','))
            T "status: a new folder is listed as its files, ignored ones left out" ($ex.Count -eq 3 -and $exP -contains 'Game/Content/NF/a.uasset' -and $exP -contains 'Game/Content/NF/sub/b.uasset' -and $exP -contains 'Game/Content/A.uasset' -and $ex[2].Index -eq 3) ($exP -join ',')
            [void](New-CL 'fold1' 'folder entry'); [void](New-CL 'other1' 'holds b'); Load-Db
            [void](Find-CL 'fold1').files.Add('Game/Content/NF'); [void](Find-CL 'other1').files.Add('Game/Content/NF/sub/b.uasset'); Save-Db
            $fe0 = Folder-Entries (Find-CL 'fold1') $ex
            $fd = Fix-FolderEntries $ex '' $true; Load-Db; $fdKeep = @((Find-CL 'fold1').files)
            $fr = Fix-FolderEntries $ex '' $false; Load-Db
            $f1 = @((Find-CL 'fold1').files); $o1 = @((Find-CL 'other1').files)
            T "folder entries: found, --dry changes nothing, then files only (another changelist's file stays there, said so)" ($fe0.Count -eq 1 -and $fdKeep.Count -eq 1 -and $fdKeep[0] -eq 'Game/Content/NF' -and $f1.Count -eq 1 -and $f1[0] -eq 'Game/Content/NF/a.uasset' -and $o1.Count -eq 1 -and $fr.Count -eq 1 -and $fr[0] -like '*1 folder entry -> 1 file*left where they are: 1 in #*other1*' -and (Folder-Entries (Find-CL 'fold1') $ex).Count -eq 0) (($fr -join ' | ') + ' :: ' + ($f1 -join ','))
            $sa = Select-ForAdd $ex @('Content/NF') 'newcl' $false
            $sb2 = Select-ForAdd $ex @('Content/NF') 'newcl' $true
            $sc2 = Select-ForAdd $ex @('Game/Content/NF/sub/b.uasset') 'newcl' $false
            T "add: through a folder only unassigned files, --take takes all, a file named exactly is moved" (@($sa.Items).Count -eq 0 -and $sa.Held.Count -eq 2 -and @($sb2.Items).Count -eq 2 -and @($sc2.Items).Count -eq 1) ('held ' + (@($sa.Held.Keys) -join ',') + ' take ' + @($sb2.Items).Count + ' exact ' + @($sc2.Items).Count)
            $origDv = ${function:Invoke-Dv}; $ccKeep = $script:CommitChars; $script:CommitChars = 10; $script:DvCalls = 0
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q) $script:DvCalls++; if ($script:DvCalls -eq 1) { return [pscustomobject]@{ Code = 0; Lines = @('New commit ID: dv.commit.9') } }; return [pscustomobject]@{ Code = 1; Lines = @('No changes found') } }
            $spOk = $true; try { Submit-Items 'fold1' @([pscustomobject]@{ Kind = 'New'; Path = 'Game/Content/NF/a.uasset' }, [pscustomobject]@{ Kind = 'Modified'; Path = 'Game/Content/A.uasset' }) 'two parts' } catch { $spOk = [string]$_ } finally { Set-Item function:script:Invoke-Dv $origDv; $script:CommitChars = $ccKeep }
            T "submit: a later part with nothing left is not an error, the new commit id is kept" ($spOk -eq $true -and $script:DvCalls -eq 2 -and $script:LastCommitId -eq 'dv.commit.9') ([string]$spOk + ' calls ' + $script:DvCalls + ' id ' + $script:LastCommitId)
            $nh = ''; try { [void](New-CL '--help' '') } catch { $nh = [string]$_ }
            T "new: a name starting with - is refused" ($nh -like '*not a changelist name*') $nh
            # ---- branch names: the workspace's rule, parent from the name
            [System.IO.File]::WriteAllLines((Dvcl-File 'branch-rule.txt'), [string[]]@('# team rule', '^((rel|fix|try|job)\d{3}-)?(job|rel|fix|try)\d{3}$', 'jobNNN from main, <parent>-jobNNN from a branch'))
            $bp1 = Branch-NameProblem 'job004'; $bp2 = Branch-NameProblem 'job004-try001'; $bp3 = Branch-NameProblem 'rural'
            Remove-Item -LiteralPath (Dvcl-File 'branch-rule.txt'); $bp4 = Branch-NameProblem 'rural'
            T "branch names: the workspace's rule checked (with its text), no rule = any name" (-not $bp1 -and -not $bp2 -and $bp3 -like "*'rural' does not follow*jobNNN from main*" -and -not $bp4) $bp3
            T "merge: a branch named <parent>-... goes back into its parent by default (longest), else none" ((Branch-Parent 'job004-try001' @('main', 'job004', 'job004-try001')) -eq 'job004' -and (Branch-Parent 'job004-try001-fix002' @('job004', 'job004-try001')) -eq 'job004-try001' -and (Branch-Parent 'job01-rural' @('main', 'job01-rural')) -eq '') 
            # ---- branch delete: merged or not, what blocks it; locks on a submit
            $origDv = ${function:Invoke-Dv}
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q) if ($a[0] -eq 'log') { return [pscustomobject]@{ Code = 0; Lines = @('', 'commit dv.commit.184 (dv.branch.1)', 'Author: a <a@x.y>', 'Date:   2026-11-21T22:25:06Z', '', "`tMerge branch job01-rural into main", '', '', 'commit dv.commit.177 (dv.branch.1)', 'Author: a <a@x.y>', 'Date:   2026-11-21T10:00:00Z', '', "`tsomething", '') } }; if ($a[0] -eq 'show') { return [pscustomobject]@{ Code = 0; Lines = @('', 'commit dv.commit.184 (dv.branch.1)', 'Merge:  dv.commit.183', 'Author: a <a@x.y>') } }; if ($a[0] -eq 'lock') { return [pscustomobject]@{ Code = 0; Lines = @('Game/Content/A.uasset locked by sam') } }; return [pscustomobject]@{ Code = 0; Lines = @() } }
            try { $bm1 = Branch-Merged 'job01-rural' 'dv.commit.183'; $bm2 = Branch-Merged 'job01' 'dv.commit.150'; $bm3 = Branch-Merged 'fresh' 'dv.commit.177'; $bm4 = Branch-Merged 'job01-rural' 'dv.commit.190'; $lnt = Lock-Note @([pscustomobject]@{ Path = 'Game/Content/A.uasset' }, [pscustomobject]@{ Path = 'Game/Content/C.uasset' }) } finally { Set-Item function:script:Invoke-Dv $origDv }
            T "branch delete: merged = its head merged in, or its head in this branch's history; a name alone is not enough" ($bm1 -and -not $bm2 -and $bm3 -and -not $bm4) ("$bm1 $bm2 $bm3 $bm4")
            T "submit: locks on its files said (path, who)" ($lnt -eq 'Locked: 1 file(s) of this submit (Game/Content/A.uasset by sam).') $lnt
            $script:Branch = 'job003'; [void](New-CL 'onjob3' 'x'); $script:Branch = ''
            $origBr = ${function:Branch-Rows}; $origCb = ${function:Current-Branch}; $origBm = ${function:Branch-Merged}
            Set-Item function:script:Branch-Rows { @([pscustomobject]@{ Name = 'main'; Head = 'dv.commit.9'; Workspaces = 'Town @ PC1 (this)' }, [pscustomobject]@{ Name = 'job001'; Head = 'dv.commit.8'; Workspaces = '' }, [pscustomobject]@{ Name = 'job002'; Head = 'dv.commit.7'; Workspaces = 'Town @ PC2' }, [pscustomobject]@{ Name = 'job003'; Head = 'dv.commit.6'; Workspaces = '' }, [pscustomobject]@{ Name = 'job005'; Head = 'dv.commit.5'; Workspaces = '' }) }
            Set-Item function:script:Current-Branch { 'main' }
            Set-Item function:script:Branch-Merged { param($n, $h) $n -eq 'job001' }
            try { $dq = @((Get-BranchDeleteProblem 'main' $false), (Get-BranchDeleteProblem 'job002' $false), (Get-BranchDeleteProblem 'job003' $false), (Get-BranchDeleteProblem 'job001' $false), (Get-BranchDeleteProblem 'job004' $false), (Get-BranchDeleteProblem 'job005' $false), (Get-BranchDeleteProblem 'job005' $true)) }
            finally { Set-Item function:script:Branch-Rows $origBr; Set-Item function:script:Current-Branch $origCb; Set-Item function:script:Branch-Merged $origBm; Remove-CL 'onjob3' }
            T "branch delete: refused on the current branch, with a workspace or a changelist on it, unknown or not merged (unless --force)" ($dq[0] -like '*workspace is on*' -and $dq[1] -like '*workspaces are on it*Town @ PC2*' -and $dq[2] -like '*changelists were made on it*onjob3*' -and $dq[3] -eq '' -and $dq[4] -like "*no branch 'job004'*" -and $dq[5] -like '*not merged*--force*' -and $dq[6] -eq '') ($dq -join ' || ')
            # ---- the offline record: a file saved after Diversion's list stays changed; a pending new file removed is gone
            # (the record and the list are put back after these two tests: the ones after them build on the earlier record)
            $bkBase = [System.IO.File]::ReadAllBytes((Dvcl-File 'baseline.tsv')); $lsF = Dvcl-File 'last-status.tsv'; $bkLs = $(if (Test-Path -LiteralPath $lsF) { [System.IO.File]::ReadAllBytes($lsF) } else { $null })
            MkF 'Game/Content/R/old.uasset' 'old'; [System.IO.File]::SetLastWriteTimeUtc((Full-Path 'Game/Content/R/old.uasset'), [DateTime]::UtcNow.AddHours(-1))
            MkF 'Game/Content/R/newp.uasset' 'new pending'
            $tList = [DateTime]::UtcNow.AddSeconds(-1)
            MkF 'Game/Content/R/late.uasset' 'saved during the submit'
            Write-Baseline @([pscustomobject]@{ Index = 1; Kind = 'New'; Path = 'Game/Content/R/newp.uasset'; Old = $null }) 'dv.commit.7' $true $tList
            Save-LastStatus @()
            Remove-Item -LiteralPath (Full-Path 'Game/Content/R/newp.uasset')
            $rk = @{}; $offR = Get-OfflinePending; foreach ($x in $offR) { $rk[$x.Path] = $x.Kind }
            T "record: a file saved after Diversion's list stays changed, an old one clean, a removed new one gone (not deleted)" ($rk['Game/Content/R/late.uasset'] -eq 'Modified' -and -not $rk.ContainsKey('Game/Content/R/old.uasset') -and -not $rk.ContainsKey('Game/Content/R/newp.uasset')) ((@($rk.Keys | Where-Object { $_ -like 'Game/Content/R/*' } | ForEach-Object { $_ + '=' + $rk[$_] })) -join ',')
            # ---- a deleted folder: its deleted files, from the record
            MkF 'Game/Content/DF/one.uasset' '1'; MkF 'Game/Content/DF/two.uasset' '2'
            Write-Baseline @() 'dv.commit.7' $true
            Remove-Item -LiteralPath (Full-Path 'Game/Content/DF') -Recurse -Force
            $xd = Expand-DeletedFolders @([pscustomobject]@{ Index = 1; Kind = 'Deleted'; Path = 'Game/Content/DF'; Old = $null }, [pscustomobject]@{ Index = 2; Kind = 'Modified'; Path = 'Game/Content/A.uasset'; Old = $null })
            T "status: a deleted folder is listed as its deleted files (a submit then sends only those chosen)" ((@($xd | ForEach-Object { $_.Kind[0] + ':' + $_.Path }) -join ',') -eq 'D:Game/Content/DF/one.uasset,D:Game/Content/DF/two.uasset,M:Game/Content/A.uasset') ((@($xd | ForEach-Object { $_.Kind + ':' + $_.Path })) -join ',')
            [System.IO.File]::WriteAllBytes((Dvcl-File 'baseline.tsv'), $bkBase); if ($null -ne $bkLs) { [System.IO.File]::WriteAllBytes($lsF, $bkLs) } else { Remove-Item -LiteralPath $lsF -ErrorAction SilentlyContinue }
            Remove-Item -LiteralPath (Full-Path 'Game/Content/R') -Recurse -Force -ErrorAction SilentlyContinue
            # ---- get latest: files changed here and on the branch
            MkF 'Game/Content/G/a.uasset' 'mine-a'; MkF 'Game/Content/G/b.uasset' 'mine-b'; MkF 'Game/Content/G/n.txt' 'mine-n'
            $gp = @([pscustomobject]@{ Kind = 'Modified'; Path = 'Game/Content/G/a.uasset' }, [pscustomobject]@{ Kind = 'Modified'; Path = 'Game/Content/G/b.uasset' }, [pscustomobject]@{ Kind = 'Deleted'; Path = 'Game/Content/G/d.uasset' }, [pscustomobject]@{ Kind = 'Renamed'; Path = 'Game/Content/G/n.txt'; Old = 'Game/Content/G/o.txt' }, [pscustomobject]@{ Kind = 'Modified'; Path = 'Game/Content/G/only-mine.uasset' })
            $gi = @('Game/Content/G/a.uasset', 'game/content/g/B.uasset', 'Game/Content/G/d.uasset', 'Game/Content/G/o.txt', 'Game/Content/G/only-theirs.uasset') | ForEach-Object { [pscustomobject]@{ Path = $_; Kind = 'M'; Commit = 'dv.commit.8'; Author = 'sam'; Date = '2026-12-20 10:00'; Desc = 'x' } }
            $gc = Get-Clashes $gp $gi
            T "get: files changed on both sides found (case, renames), the others not" ($gc.Count -eq 4 -and (@($gc | ForEach-Object { $_.Path }) -join ',') -eq 'Game/Content/G/a.uasset,Game/Content/G/b.uasset,Game/Content/G/d.uasset,Game/Content/G/n.txt' -and $gc[2].Mine -eq 'D') ((@($gc | ForEach-Object { $_.Path + '=' + $_.Mine }) -join ','))
            $gb = Backup-Files @('Game/Content/G/a.uasset', 'Game/Content/G/b.uasset', 'Game/Content/G/d.uasset') 'get'
            T "get: your versions copied first (deleted ones skipped), list kept" ($gb -and [System.IO.File]::ReadAllText([System.IO.Path]::Combine($gb, 'Game', 'Content', 'G', 'a.uasset')) -eq 'mine-a' -and @([System.IO.File]::ReadAllLines((Join-Path $gb 'files.txt'))).Count -eq 2) $gb
            $origDv = ${function:Invoke-Dv}; $script:GlArgs = ''
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q) $script:GlArgs = ($a -join ' '); if ($a[0] -eq 'update') { MkF 'Game/Content/G/a.uasset' 'theirs-a'; MkF 'Game/Content/G/b.uasset' 'theirs-b'; MkF 'Game/Content/G/d.uasset' 'theirs-d' }; return [pscustomobject]@{ Code = 0; Lines = @('Updated') } }
            try { Get-LatestResolved @($gc | Select-Object -First 3) @('Game/Content/G/b.uasset', 'game/content/g/D.uasset') $gb } finally { Set-Item function:script:Invoke-Dv $origDv }
            T "get: mixed choice = the branch's versions, then yours put back for the files you keep (a delete stays deleted)" ($script:GlArgs -eq 'update --conflict_resolution accept-incoming' -and [System.IO.File]::ReadAllText((Full-Path 'Game/Content/G/a.uasset')) -eq 'theirs-a' -and [System.IO.File]::ReadAllText((Full-Path 'Game/Content/G/b.uasset')) -eq 'mine-b' -and -not (Test-Path -LiteralPath (Full-Path 'Game/Content/G/d.uasset'))) $script:GlArgs
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q) $script:GlArgs = ($a -join ' '); return [pscustomobject]@{ Code = 0; Lines = @('Updated') } }
            try { Get-LatestResolved @($gc | Select-Object -First 2) @('Game/Content/G/a.uasset', 'Game/Content/G/b.uasset') $gb; $gl1 = $script:GlArgs; Get-LatestResolved @() @() ''; $gl2 = $script:GlArgs } finally { Set-Item function:script:Invoke-Dv $origDv }
            T "get: all yours = keep-current, nothing on both sides = plain update" ($gl1 -eq 'update --conflict_resolution keep-current' -and $gl2 -eq 'update') ($gl1 + ' | ' + $gl2)
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q) return [pscustomobject]@{ Code = 102; Lines = @('Conflicts were found in the update. Please follow this URL to resolve them: https://app.diversion.dev/merge/x1.') } }
            $gm = ''; try { Get-Latest } catch { $gm = [string]$_ } finally { Set-Item function:script:Invoke-Dv $origDv }
            T "get: conflicts explained (nothing lost, how to choose, where in Diversion)" ($gm -like '*Nothing of yours was lost*--take-incoming*https://app.diversion.dev/merge/x1') $gm
            # ---- never paused while Diversion downloads
            $origSp = ${function:Sleep-Pumped}; Set-Item function:script:Sleep-Pumped { param($ms) }
            $script:DlN = 0
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q, [bool]$b) $script:DlN++; if ($a[0] -eq 'workspace') { $script:DlPaused = $true }; if ($script:DlN -lt 3) { return [pscustomobject]@{ Code = 0; Lines = @(); Download = 'Inbound changes: 12 files' } }; return [pscustomobject]@{ Code = 0; Lines = @(); Download = '' } }
            $script:DlPaused = $false
            try { $wd = Wait-Download 5; $n1 = $script:DlN; $script:DlN = 0; Pause-Now 'test'; $pz = $script:DlPaused } finally { Set-Item function:script:Invoke-Dv $origDv; Set-Item function:script:Sleep-Pumped $origSp }
            T "sync: pause waits for the download, stay offline does not pause under one" ($wd -and $n1 -eq 3 -and -not $pz) ('wait ' + $wd + ' calls ' + $n1 + ' paused ' + $pz)
            # ---- submit checks
            $origGp = ${function:Get-Pending}; $origId = ${function:Incoming-Detail}
            Set-Item function:script:Get-Pending { param($w) [pscustomobject]@{ Files = @(); Commit = 'dv.commit.5'; Paused = $false } }
            Set-Item function:script:Incoming-Detail { param($c) [pscustomobject]@{ Path = 'Game/Content/G/a.uasset'; Kind = 'M'; Commit = 'dv.commit.6'; Author = 'sam'; Date = '2026-12-21 09:00'; Desc = 'x' } }
            $script:CheckOutOfDate = $true; $odm = ''
            try { Submit-Items 'default' @([pscustomobject]@{ Kind = 'Modified'; Path = 'Game/Content/G/a.uasset' }) 'm' } catch { $odm = [string]$_ } finally { $script:CheckOutOfDate = $false; Set-Item function:script:Get-Pending $origGp; Set-Item function:script:Incoming-Detail $origId }
            T "submit: refused when a file changed on the branch after the workspace's commit" ($odm -like '*1 file(s) changed on the branch*dv.commit.6 by sam*Get latest first*') $odm
            Set-Item function:script:Get-Pending { param($w) [pscustomobject]@{ Files = @(); Commit = 'dv.commit.6'; Paused = $false } }
            Set-Item function:script:Incoming-Detail { param($c) }
            try { $od0 = @(Find-OutOfDate @([pscustomobject]@{ Kind = 'Modified'; Path = 'Game/Content/G/a.uasset' })) } finally { Set-Item function:script:Get-Pending $origGp; Set-Item function:script:Incoming-Detail $origId }
            T "submit: nothing newer on the branch = nothing out of date (the submit goes on)" ($od0.Count -eq 0) ([string]$od0.Count)
            $big = Full-Path 'Game/Content/G/big.bin'; $fs = [System.IO.File]::Create($big); $fs.SetLength(60MB); $fs.Close()
            $ss = Size-Summary @([pscustomobject]@{ Path = 'Game/Content/G/big.bin' }, [pscustomobject]@{ Path = 'Game/Content/G/b.uasset' }, [pscustomobject]@{ Path = 'Game/Content/G/none.uasset' })
            T "submit: size shown, files over 50 MB named" ($ss -like '60.0 MB in 2 file(s); 1 over 50 MB (largest Game/Content/G/big.bin, 60.0 MB)') $ss
            Remove-Item -LiteralPath $big -Force
            # baseline written by older ignore rules (no matcher tag, a now visible file missing)
            $bl = Dvcl-File 'baseline.tsv'; $bt = @([System.IO.File]::ReadAllLines($bl)); $bt[0] = (@($bt[0].Split("`t"))[0..2] -join "`t")
            $bt = @($bt | Where-Object { -not $_.StartsWith("art/keep/scripts/y.py`t") -and -not $_.StartsWith("art/more/sub/z.txt`t") }) + @("art/drop/x.txt`t1|1"); [System.IO.File]::WriteAllLines($bl, [string[]]$bt)
            $origDep = ${function:Get-DepotPaths}
            Set-Item function:script:Get-DepotPaths { return ,@('art/', 'art/keep/', 'art/keep/scripts/', 'art/keep/scripts/y.py') }
            try { $k3 = @{}; $l3 = Get-OfflinePending; foreach ($x in $l3) { $k3[$x.Path] = $x.Kind } } finally { Set-Item function:script:Get-DepotPaths $origDep }
            T "offline: baseline from older ignore rules: newly visible committed file unchanged, uncommitted one new, hidden file on disk not deleted, earlier edits kept" (-not $k3.ContainsKey('art/keep/scripts/y.py') -and -not $k3.ContainsKey('art/drop/x.txt') -and $k3['art/more/sub/z.txt'] -eq 'New' -and $k3['Game/Content/A.uasset'] -eq 'Modified' -and $k3['Game/Content/B.uasset'] -eq 'Deleted' -and ([System.IO.File]::ReadAllLines($bl)[0]).EndsWith("`tm2")) ((@($k3.Keys) -join ','))
            # a baseline written from a list read without waiting (stay offline pause mid-upload) keeps what was pending
            Write-Baseline @() 'dv.commit.2' $false
            $k4 = @{}; $l4 = Get-OfflinePending; foreach ($x in $l4) { $k4[$x.Path] = $x.Kind }
            T "offline: baseline from an incomplete Diversion list keeps the pending files dvcl knew" ($k4['Game/Content/A.uasset'] -eq 'Modified' -and $k4['Game/Content/B.uasset'] -eq 'Deleted' -and $k4['Game/Content/C.uasset'] -eq 'Modified' -and $k4['Game/Content/New/D.uasset'] -eq 'New') ((@($k4.Keys) -join ','))
            Remove-Item -LiteralPath (Dvcl-File 'baseline.tsv')
            [void](Get-OfflinePending)
            # a baseline listing many paths the scan no longer sees (ignore rules changed) is retaken, not 1000s of deletes
            $bl = Dvcl-File 'baseline.tsv'; $extra = @(); for ($q = 0; $q -lt 1500; $q++) { $extra += ('Game/Saved/old' + $q + "`t1|1") }
            [System.IO.File]::AppendAllLines($bl, [string[]]$extra)
            $off2 = Get-OfflinePending
            T "offline: mismatched baseline retaken, no mass false deletions" ($script:BaselineFresh -and @($off2 | Where-Object { $_.Kind -eq 'Deleted' }).Count -le 1)
            T "offline: no baseline -> one is taken, flagged as fresh" ($script:BaselineFresh -and (Test-Path -LiteralPath (Dvcl-File 'baseline.tsv')))
            Set-OfflineFlag $true; $f1 = Test-OfflineFlag; Set-OfflineFlag $false
            T "offline flag set / cleared" ($f1 -and -not (Test-OfflineFlag))
            Set-OfflineFlag $true; $cp = Current-Pending; $wild = Select-Pending $cp.Files @('Content/*.uasset'); Set-OfflineFlag $false
            T "offline: add with a wildcard matches from the folder scan" ($cp.Paused -and @($wild).Count -ge 1 -and @($wild).Count -eq @($cp.Files | Where-Object { $_.Path -like '*.uasset' }).Count -and @($wild | Where-Object { $_.Path -notlike 'Game/Content/*.uasset' }).Count -eq 0) ("" + @($wild).Count + " of " + @($cp.Files).Count + " | " + (@($cp.Files | % { $_.Path }) -join ","))
            $origUe = ${function:Find-UeEngine}; Set-Item function:script:Find-UeEngine { return $null }
            Set-OfflineFlag $true; $script:Branch = 'main'
            $sw1 = ''; try { Assert-CanSwitch 'rural' $false } catch { $sw1 = $_.Exception.Message }
            $sw2 = 'x'; try { Assert-CanSwitch 'rural' $true; $sw2 = '' } catch { $sw2 = $_.Exception.Message }
            $sw3 = ''; try { Assert-CanSwitch 'main' $true } catch { $sw3 = $_.Exception.Message }
            $swc = Get-SwitchCheck 'rural' $false
            T "switch check: pending files block, reported per changelist" (@($swc.Block).Count -ge 1 -and (@($swc.Block) -join ' ') -like '*pending file*') ((@($swc.Block) + @($swc.Warn)) -join ' | ')
            Set-OfflineFlag $false; $script:Branch = ''; Set-Item function:script:Find-UeEngine $origUe
            T "branch switch: refused with pending files (counts per changelist), allowed with --take, not to the branch it is on" ($sw1 -like '*pending file(s)*--take*' -and $sw2 -eq '' -and $sw3 -like '*already on*') ($sw1 + ' | ' + $sw2 + ' | ' + $sw3)
            $id = Shelve-Local 'my work' @($off | Where-Object { $_.Path -like '*.uasset' })
            MkF 'Game/Content/A.uasset' 'changed-after-shelve'
            $ls = @(Get-LocalShelves)
            T "local shelf listed with its copied files" ($ls.Count -eq 1 -and $ls[0].Id -eq $id -and $ls[0].Count -eq 3)
            $id2 = Shelve-Local 'other work' @($off | Where-Object { $_.Path -like '*New/D.uasset' })
            $rows = @(Get-LocalShelves)
            T "two local shelves = two rows (not one row holding both)" ($rows.Count -eq 2 -and $rows[0] -isnot [array] -and $rows[0].Id -and $rows[1].Id)
            $m = Map-Shelves $rows
            T "shelves map to changelists (recorded, by name, created when missing)" ($m.ContainsKey('my_work') -and $m.ContainsKey('other_work') -and (Find-CL 'other_work'))
            T "shelf name without dvcl stamp -> changelist" ((Shelf-ClName ([pscustomobject]@{ Name = 'town_blockout_20261111-0645'; Cl = '' })) -eq 'town_blockout' -and (Shelf-ClName ([pscustomobject]@{ Name = 'x'; Cl = 'mine' })) -eq 'mine')
            T "Diversion shelf list parsed one row per shelf" (@(Read-Shelves @('shelf a_20261111-0101 (dv.shelf.1)', '  Created: today', 'shelf b (dv.shelf.2)')).Count -eq 2)
            $rf = ''; try { Remove-CL 'other_work' } catch { $rf = $_.Exception.Message }
            T "delete: a changelist that still has shelves is refused (they would bring it back)" ($rf -like '*has 1 shelf*' -and (Find-CL 'other_work')) $rf
            Delete-LocalShelf $id2; Remove-CL 'other_work'; Remove-CL 'my_work' $true
            $other = @($ls[0].Files | Where-Object { $_.Path -ne 'Game/Content/A.uasset' } | Select-Object -First 1)[0].Path
            MkF $other 'changed-other'
            Apply-LocalShelf $id @('Game/Content/A.uasset')
            T "local unshelve of selected files only" ([System.IO.File]::ReadAllText((Full-Path 'Game/Content/A.uasset')) -eq 'a2-longer' -and [System.IO.File]::ReadAllText((Full-Path $other)) -eq 'changed-other')
            Apply-LocalShelf $id
            T "local unshelve restores the shelved content" ([System.IO.File]::ReadAllText((Full-Path 'Game/Content/A.uasset')) -eq 'a2-longer' -and [System.IO.File]::ReadAllText((Full-Path $other)) -ne 'changed-other')
            Delete-LocalShelf $id
            $script:ShelvedFileText = $null
            Write-ShelvedFile @{ default = @([pscustomobject]@{ Id = 'sh_20261121-1010'; Files = @([pscustomobject]@{ Path = 'Game/S/a.uasset'; Kind = 'Modified' }) }) }
            $stx = [System.IO.File]::ReadAllText((Dvcl-File 'shelved.tsv'))
            T "shelved.tsv: one line per shelved file for Unreal" ($stx -like "#dvcl-shelved1*" -and $stx -like "*default`tsh_20261121-1010`tM`tGame/S/a.uasset*") $stx
            T "shelf order: newest stamp first" ((Shelf-Stamp ([pscustomobject]@{ Id = 'a_20261121-101500'; Name = '' })) -gt (Shelf-Stamp ([pscustomobject]@{ Id = 'dv.shelf.9'; Name = 'a_20261121-1010' })))
            T "local shelf deleted" (@(Get-LocalShelves).Count -eq 0)
            # ---- Unreal link: the Python sent to the editor, the files Get latest will write
            $uc = Ue-Code 'release_files' @('Game/Content/A b.uasset', "Game/Content/q'x.umap")
            T "unreal link: Python call with full paths (/, quotes safe)" ($uc -like "*unreal.DvclLinkLibrary.release_files(*" -and $uc -like ('*' + ((Full-Path 'Game/Content/A b.uasset') -replace '\\', '/') + '*') -and ($uc -like "*q'x.umap*" -or $uc -like '*q\u0027x.umap*'))
            $origDv = ${function:Invoke-Dv}
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q)
                if ($a[0] -eq 'log') { return [pscustomobject]@{ Code = 0; Lines = @('commit dv.commit.9', 'Author: s', 'Date: 2026-11-12T08:00:00Z', '', "`tnine", 'commit dv.commit.8', 'Author: s', '', "`teight", 'commit dv.commit.7', 'Author: s', '', "`tseven") } }
                if ($a[1] -eq 'dv.commit.9') { return [pscustomobject]@{ Code = 0; Lines = @('commit dv.commit.9', "M`tGame/X.uasset", "A`tGame/Y.umap") } }
                if ($a[1] -eq 'dv.commit.8') { return [pscustomobject]@{ Code = 0; Lines = @('commit dv.commit.8', "M`tGame/x.uasset", "D`tGame/Z.uasset") } }
                return [pscustomobject]@{ Code = 0; Lines = @("M`tGame/OLD.uasset") } }
            try { $inc = @(Incoming-Files 'dv.commit.7') } finally { Set-Item function:script:Invoke-Dv $origDv }
            T "get latest: files of the newer commits only, once each" ($inc.Count -eq 3 -and @($inc | Where-Object { $_ -ieq 'Game/OLD.uasset' }).Count -eq 0 -and @($inc | Where-Object { $_ -ieq 'Game/X.uasset' }).Count -eq 1)
            # ---- Diversion shelves, revert (dv simulated)
            T "kinds: letters kept" ((Kind-Letter 'M') -eq 'M' -and (Kind-Letter 'a') -eq 'A' -and (Kind-Letter 'Modified') -eq 'M' -and (Kind-Letter 'New') -eq 'A')
            $og = Ofpa-Group 'Game/Content/__ExternalActors__/Maps/Town/0/AB/X1Y2Z3.uasset'; $oo = Ofpa-Group 'Game/Content/__ExternalObjects__/Maps/Town/C/D1/K9.uasset'
            $o2 = Ofpa-Group 'Game/Content/__ExternalActors__/Maps/T/0/AB/X1.uasset'
            T "OFPA: a level with a short name keeps it" ($o2.Name -eq 'T')
            T "OFPA: actor file grouped under its level, plain asset not" ($og.Folder -eq 'Game/Content/__ExternalActors__/Maps/Town' -and $og.Name -eq 'Town' -and $oo.What -eq 'objects' -and $oo.Name -eq 'Town' -and $null -eq (Ofpa-Group 'Game/Content/Maps/Town.umap'))
            $so = Split-Ofpa @([pscustomobject]@{ Kind = 'M'; Path = 'Game/Content/A.uasset' }, [pscustomobject]@{ Kind = 'M'; Path = 'Game/Content/__ExternalActors__/Maps/Town/0/AB/a.uasset' }, [pscustomobject]@{ Kind = 'A'; Path = 'Game/Content/__ExternalActors__/Maps/Town/1/CD/b.uasset' }, [pscustomobject]@{ Kind = 'M'; Path = 'Game/Content/__ExternalActors__/Maps/Farm/2/EF/c.uasset' })
            T "OFPA: one group per level, counts by kind" ($so.Plain.Count -eq 1 -and $so.Groups.Count -eq 2 -and $so.Groups[0].Items.Count -eq 2 -and (Kinds-Text $so.Groups[0].Items) -eq '2 files: 1 M, 1 A')
            # stay offline: sync left on by a dvcl that is gone is paused; this process during its action is not
            $script:Paused1 = @(); $origPause = ${function:Pause-Now}
            Set-Item function:script:Pause-Now { param($w) $script:Paused1 += $w; Clear-OnlineMark }
            try {
                [System.IO.File]::WriteAllText((Dvcl-File 'online.json'), '{"pid":999999,"at":"2026-01-01T00:00:00"}')
                $r1 = Safety-Check $false $false
                Write-OnlineMark; $r2 = Safety-Check $true $false; $r3 = Safety-Check $false $false
                Set-Safety $false; Write-OnlineMark; $r4 = Safety-Check $false $false; Set-Safety $true; Clear-OnlineMark
            } finally { Set-Item function:script:Pause-Now $origPause }
            T "stay offline: a dvcl that stopped online is paused, own action left alone, off = nothing" ($r1 -like 'left on by a dvcl that stopped' -and $r2 -eq '' -and $r3 -like 'left on after*' -and $r4 -eq '' -and $script:Paused1.Count -eq 2 -and (Safety-On))
            # the online mark says who, for what, since when
            $script:OnlineWhat = 'command: selftest'; Write-OnlineMark; $wm = Read-OnlineMark; Clear-OnlineMark; $script:OnlineWhat = ''
            T "online mark: pid, what, since, at" ([int]$wm.pid -eq $PID -and $wm.what -eq 'command: selftest' -and $wm.since -and $wm.at)
            # another dvcl online for its own action (running, fresh mark): seen, its sync left on
            $pp = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\ping.exe') -ArgumentList @('-n', '30', '127.0.0.1') -WindowStyle Hidden -PassThru
            try {
                [System.IO.File]::WriteAllText((Dvcl-File 'online.json'), ('{"pid":' + $pp.Id + ',"at":"' + (Get-Date -Format s) + '","since":"' + (Get-Date -Format s) + '","what":"command: submit big"}'))
                $o1 = Get-OtherOnline; $fl = Test-OfflineFlag
                Set-Sync $false
                $o2 = Read-OnlineMark; $sc2 = Safety-Check $false $false
            } finally { Stop-Process -Id $pp.Id -Force -ErrorAction SilentlyContinue }
            Start-Sleep -Milliseconds 300
            $o3 = Get-OtherOnline; Clear-OnlineMark
            T "another dvcl online: seen, its sync not paused, its mark kept; gone once it stops" ($o1 -and $o1.what -eq 'command: submit big' -and [int]$o2.pid -eq $pp.Id -and (Test-OfflineFlag) -eq $fl -and $sc2 -eq '' -and $null -eq $o3)
            # files from Unreal: @listfile (absolute, / or \) + plain paths, made relative to the workspace
            $lf = Full-Path 'ue-list.txt'; [System.IO.File]::WriteAllLines($lf, [string[]]@((Full-Path 'Game/Content/A.uasset'), '', ((Full-Path 'Game/Content/New/D.uasset') -replace '\\', '/')))
            $ra = Read-PathArgs @(('@' + $lf), 'Game\Content\C.uasset'); Remove-Item -LiteralPath $lf
            T "file list for Unreal: @listfile + paths, made relative" ($ra.Count -eq 3 -and $ra[0] -eq 'Game/Content/A.uasset' -and $ra[1] -eq 'Game/Content/New/D.uasset' -and $ra[2] -eq 'Game/Content/C.uasset') ((@($ra) -join ','))
            $mf = Full-Path 'ue-msg.txt'; [System.IO.File]::WriteAllText($mf, "  roof pass`r`nsecond line  ")
            $lf2 = Full-Path 'ue-list2.txt'; [System.IO.File]::WriteAllLines($lf2, [string[]]@((Full-Path 'Game/Content/A.uasset')))
            $ta = Read-TextArg ('@' + $mf); $tb = Read-TextArg '@nofile here'; $es = Expand-Specs @(('@' + $lf2), '#3', 'Content/*')
            Remove-Item -LiteralPath $mf, $lf2
            T "text and specs from Unreal: @file read, other text and specs kept" ($ta -eq "roof pass`r`nsecond line" -and $tb -eq '@nofile here' -and $es.Count -eq 3 -and $es[0] -eq 'Game/Content/A.uasset' -and $es[1] -eq '#3' -and $es[2] -eq 'Content/*') ((@($es) -join ','))
            # the user folder's .diversion (Diversion's own settings) is not a workspace
            $svProf = $env:USERPROFILE
            try {
                $env:USERPROFILE = Full-Path 'fakehome'; MkF 'fakehome/.diversion/x' 'x'; MkF 'fakehome/Downloads/dvcl/a.txt' 'x'
                $fr = Find-DvRoot (Full-Path 'fakehome/Downloads/dvcl')
            } finally { $env:USERPROFILE = $svProf }
            T "setup: the user folder is not taken for a workspace" ($fr -ne (Full-Path 'fakehome'))
            $sfl = Parse-Status @('Shelf mansion_20261108-0755 contains 3 change(s):', '', 'Modified:', "`t Game/S/a.uasset", "`t Game/S/b.uasset", 'New:', "`t Game/S/n.uasset")
            Save-ShelfFiles 'dv.shelf.t1' $sfl; $rb = Read-ShelfFiles 'dv.shelf.t1'
            T "shelf files: dv shelf show parsed and kept" ($rb.Count -eq 3 -and $rb[0].Kind -eq 'M' -and $rb[2].Kind -eq 'A' -and $rb[2].Path -eq 'Game/S/n.uasset' -and $null -eq (Read-ShelfFiles 'dv.shelf.none'))
            T "dv errors: unwritten files found" (((@(Unwritten @('Restored x', 'Last error: Cannot write to Game/S/a.uasset - file is locked by Unreal', 'Last error: Cannot write to .diversion/u/P/.dv.tmp.X - file is open'))) -join ',') -eq 'Game/S/a.uasset')
            MkF 'Game/S/a.uasset' 'mine-a'; MkF 'Game/S/b.uasset' 'mine-b'
            $lk = [System.IO.File]::Open((Full-Path 'Game/S/b.uasset'), 'Open', 'ReadWrite', 'None')
            $l1 = Test-Locked 'Game/S/b.uasset'; $lk.Close()
            T "open file seen as locked, closed one not" ($l1 -and -not (Test-Locked 'Game/S/b.uasset') -and -not (Test-Locked 'Game/S/none.uasset'))
            # unshelve a Diversion shelf partly: dv applies all three, dvcl puts the other two back
            $origApply = ${function:Apply-Shelf}
            Set-Item function:script:Apply-Shelf { param($x) MkF 'Game/S/a.uasset' 'shelf-a'; MkF 'Game/S/b.uasset' 'shelf-b'; MkF 'Game/S/n.uasset' 'shelf-n' }
            try { $done = Apply-DvShelf ([pscustomobject]@{ Id = 'dv.shelf.t1' }) @('Game/S/a.uasset') } finally { Set-Item function:script:Apply-Shelf $origApply }
            T "Diversion shelf: selected files only, the others left as they were" (@($done).Count -eq 1 -and [System.IO.File]::ReadAllText((Full-Path 'Game/S/a.uasset')) -eq 'shelf-a' -and [System.IO.File]::ReadAllText((Full-Path 'Game/S/b.uasset')) -eq 'mine-b' -and -not (Test-Path -LiteralPath (Full-Path 'Game/S/n.uasset')))
            # revert: dv restore simulated; one file held open -> not touched, reported, stays pending
            MkF 'Game/S/a.uasset' 'mine-a2'
            $origDv = ${function:Invoke-Dv}
            Set-Item function:script:Invoke-Dv { param([string[]]$a, [bool]$q) if ($a[0] -eq 'restore') { MkF $a[1] ('base-' + $a[1]) }; return [pscustomobject]@{ Code = 0; Lines = @('Restored') } }
            $lk = [System.IO.File]::Open((Full-Path 'Game/S/b.uasset'), 'Open', 'ReadWrite', 'None')
            $msg = ''
            try { [void](Revert-Items 'x' @([pscustomobject]@{ Kind = 'Modified'; Path = 'Game/S/a.uasset' }, [pscustomobject]@{ Kind = 'Modified'; Path = 'Game/S/b.uasset' })) } catch { $msg = [string]$_ } finally { $lk.Close(); Set-Item function:script:Invoke-Dv $origDv }
            $bk = @(Get-ChildItem -LiteralPath (Full-Path '.dvcl/revert-backup') -Directory)
            T "revert: done where possible, open file reported (not touched), your version copied" ([System.IO.File]::ReadAllText((Full-Path 'Game/S/a.uasset')) -eq 'base-Game/S/a.uasset' -and [System.IO.File]::ReadAllText((Full-Path 'Game/S/b.uasset')) -eq 'mine-b' -and $msg -like '*not reverted*' -and $bk.Count -eq 1 -and [System.IO.File]::ReadAllText((Join-Path $bk[0].FullName 'Game/S/a.uasset')) -eq 'mine-a2')
            Save-LastHead 'main' 'dv.commit.7'; $h = Read-LastHead
            T "launch cache: branch + commit" ($h.Branch -eq 'main' -and $h.Commit -eq 'dv.commit.7')
            Save-DepotCache 'dv.commit.7' ([string[]]@('A/', 'A/b.uasset'))
            $dc = Read-DepotCache 'dv.commit.7'
            T "launch cache: depot list for the same commit only" ($dc.Length -eq 2 -and $dc[1] -eq 'A/b.uasset' -and $null -eq (Read-DepotCache 'dv.commit.8'))
        } finally {
            $script:Root = $saveRoot
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
        }
        # ---- other workspaces: the card in the shared folder, the others' cards, rows, colors
        $shKeep = @($env:DVCL_SHARE, $script:WsId, $script:RepoName, $script:WsName, $script:ShareSig, $script:ShareAt, $script:CLs, $script:Branch, $script:LastCommit, $script:LastPaused, $script:ShareOff)
        $shTmp = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), 'dvcl_share_' + [guid]::NewGuid().ToString('N'))
        try {
            $env:DVCL_SHARE = $shTmp; $script:ShareWait = $null; $wg = Share-Ready; $script:ShareWait = $null; [void][System.IO.Directory]::CreateDirectory($shTmp)
            $script:ShareOff = $false; $script:WsId = 'dv.ws.a1'; $script:RepoName = 'Town'; $script:WsName = 'Town @ PC1'
            $script:ShareSig = ''; $script:ShareAt = $null; $script:Branch = 'main'; $script:LastCommit = 'dv.commit.9'; $script:LastPaused = $false
            $fl = New-Object System.Collections.ArrayList; [void]$fl.Add('Game/B.uasset'); [void]$fl.Add('Game/Gone.uasset')
            $script:CLs = New-Object System.Collections.ArrayList
            [void]$script:CLs.Add([pscustomobject]@{ id = 3; name = 'roof'; desc = "roof tiles`nsecond line"; branch = 'main'; files = $fl })
            $pd = @([pscustomobject]@{ Kind = 'Modified'; Path = 'Game/A.uasset' }, [pscustomobject]@{ Kind = 'New'; Path = 'Game/B.uasset' })
            $w1 = Write-ShareCard $pd; $cf = Share-File
            $j = $(if (Test-Path -LiteralPath $cf) { [System.IO.File]::ReadAllText($cf) | ConvertFrom-Json } else { $null })
            $w2 = Write-ShareCard $pd
            $script:ShareSig = ''; $script:ShareAt = $null; $w3 = Write-ShareCard $pd
            $w4 = Write-ShareCard @($pd[0])
            T "share: the card has branch, commit, default and each changelist with its pending files" ($w1 -and $j -and $cf -like '*Town*dv.ws.a1.json' -and $j.ws -eq 'Town @ PC1' -and $j.commit -eq 'dv.commit.9' -and $j.sync -eq 'on' -and $j.n -eq 2 -and $j.def.n -eq 1 -and @($j.def.files)[0] -eq 'M Game/A.uasset' -and @($j.cls).Count -eq 1 -and @($j.cls)[0].n -eq 1 -and @(@($j.cls)[0].files)[0] -eq 'A Game/B.uasset' -and @($j.cls)[0].desc -eq 'roof tiles') ([string]$w1 + ' ' + $cf + ' ' + $(if ($j) { $j | ConvertTo-Json -Depth 5 -Compress } else { 'no card' }))
            T "share: the same is not written again (also by another dvcl of the workspace), a change is; a folder that is not there is left alone" (-not $w2 -and -not $w3 -and $w4 -and -not $wg) ("$w2 $w3 $w4 $wg")
            $oc = [ordered]@{ v = 1; repo = 'Town'; ws = 'Town @ PC2'; wsId = 'dv.ws.b2'; branch = 'main'; commit = 'dv.commit.7'; sync = 'off'; n = 0; def = [ordered]@{ n = 0; files = @() }; cls = @(); at = [DateTime]::UtcNow.AddMinutes(-30).ToString('o') }
            $rd = Split-Path -Parent $cf
            foreach ($nf in 'dv.ws.b2.json', 'dv.ws.b2 (1).json') { [System.IO.File]::WriteAllText([System.IO.Path]::Combine($rd, $nf), (ConvertTo-Json -InputObject $oc -Depth 5 -Compress)) }
            [System.IO.File]::WriteAllText([System.IO.Path]::Combine($rd, 'dv.ws.c3.json'), '{ not json')
            $cards = @(Read-ShareCards)
            T "share: the others' cards read; its own, a sync tool's copy and a broken file left out" ($cards.Count -eq 1 -and [string]$cards[0].wsId -eq 'dv.ws.b2') ([string]$cards.Count)
            $wl = @(Parse-Workspaces @('workspace Town @ PC1 (dv.ws.a1)', '    branch dv.branch.1', 'workspace Town @ PC2 (dv.ws.b2)', '    branch dv.branch.1', 'workspace Town @ PC3 (dv.ws.c3)', '    branch dv.branch.2'))
            $lg = @(Parse-Log @('commit dv.commit.9', 'commit dv.commit.8', 'commit dv.commit.7'))
            $rows = @(Workspace-Rows $wl @{ 'dv.branch.1' = 'main'; 'dv.branch.2' = 'job01' } @{} $lg (Share-Card $pd 'main' 'dv.commit.9' $true) $cards 'main' @{})
            T "workspaces: one row each, this one first; commits behind counted; without a card its pending is unknown" ($rows.Count -eq 3 -and $rows[0].This -and (Ws-PositionText $rows[0]) -eq 'up to date' -and (Ws-PendingText $rows[0]) -eq '2 files: default 1, #3 1' -and $rows[1].Name -eq 'Town @ PC2' -and (Ws-PositionText $rows[1]) -eq '2 behind' -and (Ws-PendingText $rows[1]) -eq 'nothing pending' -and (Ws-SeenText $rows[1].At) -eq '30 min ago' -and $rows[1].Sync -eq 'off' -and $rows[2].Branch -eq 'job01' -and -not $rows[2].Known -and (Ws-PendingText $rows[2]) -like 'unknown*' -and (Ws-PositionText $rows[2]) -eq '') ((@($rows | ForEach-Object { $_.Name + '|' + $_.This + '|' + (Ws-PositionText $_) + '|' + (Ws-PendingText $_) + '|' + (Ws-SeenText $_.At) })) -join ' ; ')
            $hd = Parse-BranchHeads @('* branch main (dv.branch.1)', '    commit dv.commit.9', '  branch job01 (dv.branch.2)', '    commit dv.commit.12')
            $rj = @(Workspace-Rows $wl @{ 'dv.branch.1' = 'main'; 'dv.branch.2' = 'job01' } $hd $lg $null @([pscustomobject]@{ v = 1; ws = 'Town @ PC3'; wsId = 'dv.ws.c3'; branch = 'job01'; commit = 'dv.commit.10'; n = 0; def = $null; cls = @(); at = '' }) 'main' @{})
            $rj3 = @($rj | Where-Object { $_.Id -eq 'dv.ws.c3' })
            T "workspaces: on another branch, behind its head or not (dv branch lists the heads)" ($hd['job01'] -eq 'dv.commit.12' -and $rj3.Count -eq 1 -and (Ws-PositionText $rj3[0]) -eq 'behind its branch') ([string]$hd.Count)
            $k1 = Ws-Colors @('dv.ws.a1', 'dv.ws.b2', 'dv.ws.c3') @{}; $k2 = Ws-Colors @('dv.ws.c3', 'dv.ws.a1', 'dv.ws.b2') @{}
            Save-WsNote 'colors' 'dv.ws.b2' '#abcdef'; $kc = Read-WsColors; $k3 = Ws-Colors @('dv.ws.a1', 'dv.ws.b2') $kc; Save-WsNote 'colors' 'dv.ws.b2' ''; $kr = Read-WsColors
            Save-WsNote 'names' 'dv.ws.b2' ' Laptop '; $rn = @(Workspace-Rows $wl @{ 'dv.branch.1' = 'main' } @{} $lg (Share-Card $pd 'main' 'dv.commit.9' $true) $cards 'main' @{} (Read-WsNotes 'names'))
            T "workspaces: the name you give one is shown (kept in the shared folder), else its computer" ($rn[0].Short -eq 'PC1' -and $rn[1].Short -eq 'Laptop' -and (Ws-FullName $rn[1]) -eq 'Laptop  (Town @ PC2)' -and (Ws-FullName $rn[0]) -eq 'Town @ PC1') ((@($rn | ForEach-Object { $_.Short }) -join ','))
            T "workspaces: a color each, the same in any order, never twice; a chosen one kept in the shared folder until reset" ($k1['dv.ws.a1'] -eq $k2['dv.ws.a1'] -and $k1['dv.ws.b2'] -eq $k2['dv.ws.b2'] -and @($k1.Values | Sort-Object -Unique).Count -eq 3 -and $k3['dv.ws.b2'] -eq '#ABCDEF' -and -not $kr.ContainsKey('dv.ws.b2')) ((@($k1.Values) -join ',') + ' ' + $k3['dv.ws.b2'])
            $kl = @((Keep-List @() $pd $true).Count, (Keep-List $pd @() $true).Count, (Keep-List @() $pd $false).Count, (Keep-List @($pd[0]) @($pd[1]) $true)[0].Path)
            T "status: while Diversion is still syncing the list from before stays (it lists nothing until it is done)" (($kl -join ',') -eq '2,2,0,Game/A.uasset') ($kl -join ',')
            [void](Read-Status ([pscustomobject]@{ Code = 0; Lines = @('In repo Village dv.repo.r1', 'On branch main dv.branch.1', 'Cloud workspace is over commit dv.commit.43', 'Working in workspace Town @ PC9 (dv.ws.z9)', 'Your workspace has no changes.') }))
            T "status: the workspace id and the repository are read (the card's file and folder)" ((Ws-Id) -eq 'dv.ws.z9' -and (Ws-Identity).Repo -eq 'Village' -and $script:LastCommit -eq 'dv.commit.43') ((Ws-Id) + ' ' + (Ws-Identity).Repo + ' ' + $script:LastCommit)
        } finally {
            $env:DVCL_SHARE = $shKeep[0]; $script:WsId = $shKeep[1]; $script:RepoName = $shKeep[2]; $script:WsName = $shKeep[3]; $script:ShareSig = $shKeep[4]; $script:ShareAt = $shKeep[5]; $script:CLs = $shKeep[6]; $script:Branch = $shKeep[7]; $script:LastCommit = $shKeep[8]; $script:LastPaused = $shKeep[9]; $script:ShareOff = $shKeep[10]; $script:ShareWait = $null
            if (Test-Path -LiteralPath $shTmp) { Remove-Item -LiteralPath $shTmp -Recurse -Force -ErrorAction SilentlyContinue }
        }
    } finally {
        if (Test-Path $script:Db) { Remove-Item $script:Db -Force }
    }
    Write-Host ""
    $msg = "SELFTEST: " + $script:ok + " passed, " + $script:ko + " failed"
    if ($script:ko -eq 0) { Write-Host $msg -ForegroundColor Green } else { Write-Host $msg -ForegroundColor Red; exit 1 }
}

# Pending files now: offline (sync paused or offline flag) = dvcl's folder scan, as in the window
function Current-Pending {
    if (Test-OfflineFlag) { return [pscustomobject]@{ Files = (Get-OfflinePending); Branch = ''; Commit = ''; Paused = $true; Syncing = $false } }
    $st = Get-Pending
    if ($st.Paused) { $st.Files = Get-OfflinePending }
    return $st
}

# File arguments: paths, or @listfile (one path per line, UTF-8; the Unreal revision control uses it)
function Read-PathArgs($items) {
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($a in @($items)) {
        $a = [string]$a
        if ($a.StartsWith('@')) { foreach ($l in [System.IO.File]::ReadAllLines($a.Substring(1), [System.Text.Encoding]::UTF8)) { if ($l.Trim()) { $out.Add((Norm $l)) } } }
        elseif ($a) { $out.Add((Norm $a)) }
    }
    return ,$out.ToArray()
}
# "@file" = the text of that file (descriptions from Unreal), else the text itself
function Read-TextArg([string]$a) {
    if ($a.StartsWith('@') -and [System.IO.File]::Exists($a.Substring(1))) { return ([System.IO.File]::ReadAllText($a.Substring(1), [System.Text.Encoding]::UTF8)).Trim() }
    return $a
}
# file specs: "@listfile" expands to its paths, anything else stays as given (#numbers, folders, wildcards)
function Expand-Specs($specs) {
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($s in @($specs)) { $s = [string]$s; if ($s.StartsWith('@') -and [System.IO.File]::Exists($s.Substring(1))) { foreach ($p in (Read-PathArgs @($s))) { $out.Add($p) } } elseif ($s) { $out.Add($s) } }
    return ,$out.ToArray()
}
# changelist argument: a name, or "default" ('#3' / '3' already turned into the name)
function Resolve-ClArg([string]$a) {
    if (-not $a) { Fail "usage: dvcl $cmd <cl> [@listfile|file...] [-y]" }
    if ($a -ieq 'default') { return 'default' }
    $c = Find-CL $a; if (-not $c) { Fail ("no changelist '" + $a + "'") }
    return $c.name
}
# Files with your own changes among these (an unshelve would overwrite them)
function Mine-Overwritten([string[]]$paths) {
    $pend = Path-Set @((Current-Pending).Files | ForEach-Object { $_.Path })
    return ,@(@($paths) | Where-Object { $_ -and $pend.Contains([string]$_) })
}
function Path-Set($paths) {
    $s = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($p in @($paths)) { [void]$s.Add([string]$p) }
    return ,$s
}

function Submit-Cli([string]$name, $argv, [bool]$yes) {
    $st = Wait-Upload
    # paused while dv was waiting for the upload (stay offline, another dvcl): the list is not complete
    if ($st.Paused) { Fail "sync was paused before Diversion finished uploading: nothing submitted. Run the submit again (big uploads can take a while)." }
    Submit-One $name $argv $yes $st
    Record-AfterSubmit
}

# Several changelists in one go: online once, one commit each in the order given, the record once at the
# end. One that fails stops it there, and it says which ones went in.
function Submit-Many([string[]]$names, [bool]$yes) {
    $st = Wait-Upload
    if ($st.Paused) { Fail "sync was paused before Diversion finished uploading: nothing submitted. Run the submit again (big uploads can take a while)." }
    $done = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($n in $names) {
            if ($done.Count) { $st = Get-Pending $false }
            Say ("---- " + ($done.Count + 1) + "/" + $names.Count + ": " + $n) 'Cyan'
            Submit-One $n @($n) $yes $st
            $done.Add($n)
        }
    } catch {
        $rest = @($names | Select-Object -Skip ($done.Count + 1))
        Say ("Submitted: " + $(if ($done.Count) { $done -join ', ' } else { 'none' }) + ". Stopped at '" + $names[$done.Count] + "'." + $(if ($rest.Count) { " Not tried: " + ($rest -join ', ') + "." } else { '' })) 'Yellow'
        if ($done.Count) { Record-AfterSubmit }
        throw
    }
    Record-AfterSubmit
    Say ("Submitted " + $done.Count + " changelist(s): " + ($done -join ', ') + ".") 'Green'
}

# One changelist (or default with a message) against Diversion's list $st: checks, preview, confirm, commit
function Submit-One([string]$name, $argv, [bool]$yes, $st) {
            if ($name -ieq 'default') {
                $desc = (Read-TextArg ((@($argv | Select-Object -Skip 1) -join ' ').Trim())).Trim()
                if (-not $desc) { Fail "default needs a message: dvcl submit default ""your message""" }
            } else {
                $c = Find-CL $name; if (-not $c) { Fail ("no changelist '" + $name + "'") }
                $bp = ClBranch-Problem $c $st.Branch; if ($bp) { Fail ("not submitted: " + $bp) }
                if (-not $c.desc) { Fail ("'" + $name + "' has no description: dvcl desc " + $name + " ""what you did""") }
                $fe = Folder-Entries $c $st.Files
                if ($fe.Count) { Fail ("not submitted: '" + $name + "' holds " + $fe.Count + " folder entr" + $(if ($fe.Count -eq 1) { 'y' } else { 'ies' }) + " (" + $fe[0] + $(if ($fe.Count -gt 1) { ', ...' } else { '' }) + "). A submit sends files only. Turn them into files first: dvcl fix-folders " + $name + " (see what it does: --dry; files other changelists hold stay there), then submit again.") }
                $desc = $c.desc
            }
            $items = Get-CLItems $st.Files $name
            if ($items.Count -eq 0) {
                $c2 = Find-CL $name
                if ($c2 -and $c2.files.Count) { Fail ("none of the " + $c2.files.Count + " file(s) of '" + $name + "' is in Diversion's pending list yet (upload not finished?): nothing submitted, try again later") }
                Fail "no pending files in this changelist"
            }
            Say ("Submit '" + $name + "' : """ + $desc + """") 'Cyan'
            foreach ($p in $items) { Say ("   {0}  {1}" -f (Kind-Letter $p.Kind), $p.Path) }
            Say ("   " + (Size-Summary $items)) 'Gray'
            $ln = Lock-Note $items; if ($ln) { Say ("   " + $ln) 'Yellow' }
            Confirm-Or-Exit ("Commit these " + $items.Count + " path(s)?") $yes
            Submit-Items $name $items $desc $st.Files
}

# after a submit the workspace is at a new commit: the offline record is taken again there
function Record-AfterSubmit {
    try { Wait-Commit $script:LastCommitId; Refresh-Record } catch { Say ("WARNING: the offline record was not refreshed (" + $_.Exception.Message + "): dvcl record") 'Yellow' }
}

# Diversion exchanges files only with sync on: on for this command only, then back off
function With-Sync([scriptblock]$sb) {
    $was = (Test-OfflineFlag) -or (Get-Pending $false).Paused
    if ($was) { Set-Sync $true }
    try { & $sb } finally { if ($was) { Set-Sync $false } }
}

# ---------------------------------------------------------------- main
# dvcl.cmd passes its whole command line in DVCL_LINE (any characters survive); direct runs use $args
$argv = @($args)
$rawLine = $env:DVCL_LINE
if ($null -ne $rawLine) { Remove-Item env:DVCL_LINE; $argv = @(Split-CmdLine $rawLine) }
$cmd = 'status'
if ($argv.Count -gt 0) { $cmd = $argv[0].ToLowerInvariant(); $argv = @($argv | Select-Object -Skip 1) }
# dvcl args ... : prints the arguments as dvcl received them (checks what a script or shell passes)
if ($cmd -eq 'args') { Write-Output ('ARGS ' + $argv.Count + ' :: ' + ($argv -join ' | ')); exit 0 }
$yes = $false
if ($argv -contains '-y') { $yes = $true; $argv = @($argv | Where-Object { $_ -ne '-y' }) }

if ($cmd -in 'help', '-h', '--help', '/?') { Show-Help; exit 0 }
if ($argv.Count -gt 0 -and [string]$argv[0] -in '--help', '-h', '/?') { Show-Help; exit 0 }
if ($cmd -eq 'selftest') { Run-SelfTest; exit 0 }

$root = Find-DvRoot (Get-Location).Path
if (-not $root) { Write-Host "Not inside a Diversion workspace (no .diversion folder above $((Get-Location).Path)). cd into your repo first." -ForegroundColor Red; exit 1 }
Set-DvRoot $root
# a changelist can be given by its number: dvcl submit 12 (or CL12, #12)
if ($cmd -in 'desc', 'add', 'move', 'mv', 'delete', 'submit', 'revert', 'shelve', 'shelve-files', 'unshelve-files', 'delete-shelved' -and $argv.Count -gt 0 -and $argv[0] -match '^(#|cl ?)?\d+$') {
    Load-Db; $c = Find-CL $argv[0]; if ($c) { $argv[0] = $c.name }
}
Write-Log ("==== dvcl " + $cmd + " " + ($argv -join ' '))
# what this command goes online for (shown by other dvcl while it runs)
$script:OnlineWhat = ('command: ' + $cmd + ' ' + ((@($argv | Select-Object -First 1) | ForEach-Object { if ([string]$_ -like '@*') { '(files)' } else { [string]$_ } }) -join '')).Trim()
# stay offline: sync left on by a dvcl that stopped (or turned on elsewhere) is paused first
if ($cmd -notin 'safety', 'sync') { try { [void](Safety-Check $false $true) } catch { Write-Host ("Stay offline check: " + $_.Exception.Message) -ForegroundColor Yellow } }

try {
    switch ($cmd) {
        'report' {
            $lines = @(Get-Content -LiteralPath $script:Log -Tail 200 -Encoding UTF8)
            ($lines -join "`r`n") | Set-Clipboard
            Write-Host ("Copied the last " + $lines.Count + " log lines to the clipboard.") -ForegroundColor Green
        }

        { $_ -in 'status', 'st', 'list', 'ls' } {
            $st = Get-Pending $false; $script:Branch = $st.Branch
            $sync = 'sync on'
            if ($st.Syncing) { $sync = 'sync on, still syncing (list may be incomplete)' }
            if ($st.Paused -or (Test-OfflineFlag)) {
                $st.Files = Get-OfflinePending
                $sync = 'OFFLINE: pending files from dvcl''s folder scan (dvcl sync on = go online)'
                if ($script:BaselineFresh) { $sync += '; tracking started now, earlier offline edits may be missing' }
                $rn = Record-Note $st.Commit; if ($rn) { Say ('WARNING: ' + $rn) 'Yellow' }
            } elseif (-not $st.Syncing) { Save-LastStatus $st.Files }
            Say ("Repo " + $script:Root + "  |  branch " + $st.Branch + "  |  " + $st.Commit + "  |  " + $sync) 'DarkGray'
            Show-List $st.Files
            if (-not $st.Syncing) { try { [void](Write-ShareCard $st.Files) } catch {} }
        }

        { $_ -in 'workspaces', 'ws' } {
            $detail = ($argv -contains '-v')
            $st = Get-Pending $false; $script:Branch = $st.Branch
            $off = ($st.Paused -or (Test-OfflineFlag))
            if ($off) { $st.Files = Get-OfflinePending }
            elseif ($st.Syncing) { $st.Files = Keep-List $st.Files @(Read-PendingFile) $true; Say 'Diversion is still syncing: the pending files are the last whole list.' 'Yellow' }
            if ($off -or -not $st.Syncing) { try { [void](Write-ShareCard $st.Files) } catch {} }
            $wd = Get-WorkspaceData
            $mine = Share-Card $st.Files $st.Branch $st.Commit (-not $off)
            $rows = @(Workspace-Rows $wd.List $wd.Ids $wd.Heads $wd.Log $mine @(Read-ShareCards) $st.Branch (Read-WsColors) (Read-WsNotes 'names'))
            if ($argv.Count -and [string]$argv[0] -ieq 'name') {
                if ($argv.Count -lt 3) { Fail 'usage: dvcl workspaces name <workspace> <name to show>   (- : as in Diversion)' }
                if (-not (Share-Ready)) { Fail 'the names are kept in the shared folder: dvcl share <folder> first' }
                $q = [string]$argv[1]
                $hit = @($rows | Where-Object { $_.Id -ieq $q -or $_.Short -ieq $q -or $_.Name -ieq $q -or ($q -ieq 'this' -and $_.This) })
                if ($hit.Count -ne 1) { Fail ("'" + $q + "': " + $hit.Count + ' workspaces. Yours: ' + ((@($rows | ForEach-Object { $_.Short }) -join ', '))) }
                $nn = ((@($argv | Select-Object -Skip 2)) -join ' ').Trim(); if ($nn -eq '-') { $nn = '' }
                Save-WsNote 'names' $hit[0].Id $nn
                Say ($hit[0].Name + ' is shown as ' + $(if ($nn) { $nn } else { 'in Diversion' }) + ' on all your computers.') 'Green'
                break
            }
            $sd = Share-Dir
            if ($sd) { Say ('Shared folder: ' + [System.IO.Path]::Combine($sd, (Share-RepoFolder))) 'DarkGray' }
            else { Say "Not shared: dvcl share <folder>, a folder synced between your computers, shows the other workspaces' pending changelists here" 'DarkGray' }
            foreach ($r in $rows) {
                $pos = Ws-PositionText $r; $seen = Ws-SeenText $r.At
                $line = ('{0,-40} {1,-12} {2,-16} {3,-13} {4}' -f ((Ws-FullName $r) + $(if ($r.This) { ' (this)' } else { '' })), $r.Branch, $(if ($r.Commit) { $r.Commit } else { '-' }), $(if ($pos) { $pos } else { '-' }), (Ws-PendingText $r))
                if (-not $r.This -and $seen) { $line += '   seen ' + $seen }
                if (-not $r.This -and $r.Sync -eq 'off') { $line += ', sync off' }
                Say $line $(if ($r.This) { 'Cyan' } else { 'Gray' })
                if (-not $r.Card) { continue }
                $groups = New-Object System.Collections.ArrayList
                if ($r.Default -gt 0) { [void]$groups.Add(@('default', [int]$r.Default, @($r.Card.def.files))) }
                foreach ($c in @($r.Cls)) { [void]$groups.Add(@(('#' + $c.id + ' ' + $c.name), [int]$c.n, @($c.files))) }
                foreach ($g in $groups) {
                    Say ('     ' + $g[0] + '  (' + $g[1] + ')') 'DarkGray'
                    if ($detail) {
                        foreach ($l in @($g[2])) { Say ('        ' + $l) 'DarkGray' }
                        $more = [int]$g[1] - @($g[2]).Count; if ($more -gt 0) { Say ('        ... and ' + $more + ' more') 'DarkGray' }
                    }
                }
            }
        }

        'share' {
            if ($argv.Count -eq 0) {
                $sd = Share-Dir; $sf = Share-File
                if ($sd) { Say ('Shared folder: ' + $sd + $(if ($sf) { '   (this workspace: ' + $sf + ')' } else { '' })) }
                else { Say 'Not shared. dvcl share <folder>: a folder synced between your computers (Google Drive, OneDrive, Dropbox, a network share), the same one on each.' }
                break
            }
            if ([string]$argv[0] -ieq 'off') {
                $sf = Share-File; Set-ShareDir ''
                Say ('Not shared any more from this computer.' + $(if ($sf -and (Test-Path -LiteralPath $sf)) { ' The last card stays in ' + $sf + ' (delete it there if you want).' } else { '' })) 'Green'
                break
            }
            $dir = [System.IO.Path]::GetFullPath([string]$argv[0])
            if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
                $par = Split-Path -Parent $dir
                if (-not $par -or -not (Test-Path -LiteralPath $par -PathType Container)) { Fail ('no folder ' + $dir) }
                New-Item -ItemType Directory -Path $dir | Out-Null
            }
            Set-ShareDir $dir
            $st = Get-Pending $false; $script:Branch = $st.Branch
            if ($st.Paused -or (Test-OfflineFlag)) { $st.Files = Get-OfflinePending } elseif ($st.Syncing) { $st.Files = Keep-List $st.Files @(Read-PendingFile) $true }
            [void](Write-ShareCard $st.Files)
            Say ('Shared folder: ' + (Share-Dir) + '. This workspace: ' + $(if (Share-File) { Share-File } else { 'its card is written once Diversion has answered (dvcl status)' }) + '. Pick the same folder on your other computers.') 'Green'
        }

        'new'  {
            # dvcl new @descfile (Unreal): the name is made from the description
            if ([string]$argv[0] -like '@*') { [void](New-CL '' (Read-TextArg ([string]$argv[0]))) }
            else { [void](New-CL $argv[0] ((@($argv | Select-Object -Skip 1)) -join ' ')) }
        }

        'desc' {
            Set-CLDesc $argv[0] (Read-TextArg ((@($argv | Select-Object -Skip 1)) -join ' '))
            Say ("Description of '" + $argv[0] + "' updated.") 'Green'
        }

        { $_ -in 'add', 'move', 'mv' } {
            $name = $argv[0]; Check-Name $name
            $take = $argv -contains '--take'
            $specs = Expand-Specs @($argv | Select-Object -Skip 1 | Where-Object { $_ -ne '--take' }); if ($specs.Count -eq 0) { Fail "nothing to add: give #numbers, files, folders or wildcards" }
            $st = Current-Pending
            if (Find-CL $name) { foreach ($l in (Fix-FolderEntries $st.Files $name)) { Say ('Folder entries turned into files: ' + $l) 'Yellow' } }
            $fa = Select-ForAdd $st.Files $specs $name $take
            foreach ($p in $fa.Items) { Say ("   -> " + $name + " : " + $p.Path) }
            foreach ($k in $fa.Held.Keys) { Say ("   " + $fa.Held[$k] + " file(s) left in " + $k + " (name them one by one, or --take, to move them)") 'Yellow' }
            if (@($fa.Items).Count) { Move-ToCL $name $fa.Items } else { Say "Nothing moved." 'Yellow' }
        }

        { $_ -in 'remove', 'rm' } {
            if ($argv.Count -eq 0) { Fail "nothing to remove" }
            $st = Current-Pending
            $sel = Select-Pending $st.Files (Expand-Specs $argv)
            Move-ToCL 'default' $sel
        }

        'delete' { Remove-CL $argv[0] }

        'submit' {
            $name = $argv[0]; if (-not $name) { Fail "usage: dvcl submit <cl>  |  dvcl submit default ""message""" }
            # offline: online for this submit only, then offline again (as the window does)
            $names = @($argv | Where-Object { $_ -and -not ([string]$_).StartsWith('-') })
            if ($name -ine 'default' -and $names.Count -gt 1) {
                # several changelists: all known before going online, else nothing is done
                Load-Db
                foreach ($n in $names) { if (-not (Find-CL $n)) { Fail ("no changelist '" + $n + "': nothing submitted") } }
                $script:SubNames = [string[]]$names; $script:SubYes = $yes
                With-Sync { Submit-Many $script:SubNames $script:SubYes }
            } else {
                $script:SubName = $name; $script:SubArgs = $argv; $script:SubYes = $yes
                With-Sync { Submit-Cli $script:SubName $script:SubArgs $script:SubYes }
            }
        }

        'safety' {
            $a = ([string]$argv[0]).ToLowerInvariant()
            if ($a -eq 'on') { Set-Safety $true; [void](Safety-Check $false $true) } elseif ($a -eq 'off') { Set-Safety $false } elseif ($a) { Fail "usage: dvcl safety on|off" }
            Say ("Stay offline: " + $(if (Safety-On) { 'on (sync only during an action, never left on)' } else { 'off (dvcl sync on keeps sync on)' }))
        }

        'shelf' {
            if (([string]$argv[0]).ToLowerInvariant() -ne 'delete' -or -not $argv[1]) { Fail "usage: dvcl shelf delete <shelf name or id>" }
            $loc = @(Get-LocalShelves | Where-Object { $_.Id -ieq $argv[1] })
            if ($loc.Count) { Confirm-Or-Exit ("Delete local shelf '" + $loc[0].Id + "'?") $yes; Delete-LocalShelf $loc[0].Id; Say ("Deleted local shelf '" + $loc[0].Id + "'.") 'Green' }
            else {
                $sh = @(Get-Shelves | Where-Object { $_.Id -ieq $argv[1] -or $_.Name -ieq $argv[1] })
                if ($sh.Count -eq 0) { Fail ("no shelf '" + $argv[1] + "' (dvcl shelves)") }
                Confirm-Or-Exit ("Delete Diversion shelf '" + $sh[0].Name + "'? Cannot be undone.") $yes
                $script:DelShelf = $sh[0].Id
                With-Sync { Delete-Shelf $script:DelShelf }
            }
        }


        'revert' {
            $name = $argv[0]; if (-not $name) { Fail "usage: dvcl revert <cl>" }
            if ($name -ine 'default' -and -not (Find-CL $name)) { Fail ("no changelist '" + $name + "'") }
            $pre = Get-CLItems (Current-Pending).Files $name
            if ($pre.Count -eq 0) { Fail "no pending files in this changelist" }
            Say ("Revert '" + $name + "' : local changes will be DISCARDED (your versions copied to .dvcl\revert-backup)") 'Cyan'
            foreach ($p in $pre) { Say ("   {0}  {1}" -f (Kind-Letter $p.Kind), $p.Path) }
            Confirm-Or-Exit ("Revert these " + $pre.Count + " path(s)?") $yes
            With-Sync { $items = Get-CLItems (Get-Pending).Files $name; [void](Revert-Items $name $items) }
        }

        # used by Unreal's revision control "dvcl": files given by path (or @listfile), whatever changelist
        'revert-files' {
            $want = Read-PathArgs $argv
            if ($want.Count -eq 0) { Fail "usage: dvcl revert-files <file...|@listfile> [-y]" }
            $script:RfSet = Path-Set $want
            $pre = @((Current-Pending).Files | Where-Object { $script:RfSet.Contains($_.Path) })
            if ($pre.Count -eq 0) { Fail "none of these files has a pending change" }
            Say ('Revert ' + $pre.Count + ' file(s): local changes will be DISCARDED (your versions copied to .dvcl\revert-backup)') 'Cyan'
            foreach ($p in $pre) { Say ("   {0}  {1}" -f (Kind-Letter $p.Kind), $p.Path) }
            Confirm-Or-Exit ("Revert these " + $pre.Count + " path(s)?") $yes
            try { With-Sync { $items = @((Get-Pending).Files | Where-Object { $script:RfSet.Contains($_.Path) }); [void](Revert-Items '' $items) } }
            finally { try { Write-PendingFile (Current-Pending).Files } catch {} }
        }

        'submit-files' {
            if ($argv.Count -lt 2) { Fail "usage: dvcl submit-files <@listfile> <@messagefile|message> [-y]" }
            $want = Read-PathArgs @($argv[0])
            $m = [string]$argv[1]; if ($m.StartsWith('@')) { $m = [System.IO.File]::ReadAllText($m.Substring(1), [System.Text.Encoding]::UTF8) }
            $script:SfDesc = $m.Trim(); if (-not $script:SfDesc) { Fail "a description is required to submit" }
            if ($want.Count -eq 0) { Fail "no file to submit" }
            $script:SfSet = Path-Set $want; $script:SfYes = $yes
            try {
                With-Sync {
                    $st = Wait-Upload
                    if ($st.Paused) { Fail "sync was paused before Diversion finished uploading: nothing submitted. Submit again." }
                    $items = Select-WithNewFolders $st.Files $script:SfSet
                    if ($items.Count -eq 0) { Fail "none of these files is in Diversion's pending list: nothing submitted" }
                    Say ('Submit ' + $items.Count + ' file(s): "' + $script:SfDesc + '"') 'Cyan'
                    foreach ($p in $items) { Say ("   {0}  {1}" -f (Kind-Letter $p.Kind), $p.Path) }
                    Say ("   " + (Size-Summary $items)) 'Gray'
                    $ln = Lock-Note $items; if ($ln) { Say ("   " + $ln) 'Yellow' }
                    Confirm-Or-Exit ("Commit these " + $items.Count + " path(s)?") $script:SfYes
                    Submit-Items '' $items $script:SfDesc $st.Files
                    Record-AfterSubmit
                }
            } finally { try { Write-PendingFile (Current-Pending).Files } catch {} }
        }

        'branches' {
            $st = Get-Pending $false; $script:Branch = $st.Branch
            Say ("Current branch: " + $st.Branch) 'Cyan'
            foreach ($b in (Get-Branches)) { Say ($(if ($b -ieq $st.Branch) { '* ' } else { '  ' }) + $b) }
            $mine = @($script:CLs | Where-Object { $_.branch -and $_.branch -ine $st.Branch })
            if ($mine.Count) { Say ('Changelists of other branches: ' + ((@($mine | ForEach-Object { '#' + $_.id + ' ' + $_.name + ' (' + $_.branch + ')' })) -join ', ')) 'DarkYellow' }
        }

        'branch' {
            $sub = ([string]$argv[0]).ToLowerInvariant(); $bn = [string]$argv[1]
            $take = $argv -contains '--take'
            switch ($sub) {
                'new' {
                    if ($bn -notmatch '^[A-Za-z0-9_\-\.]{1,60}$') { Fail "usage: dvcl branch new <name> (letters, digits, _ - .)" }
                    $np = Branch-NameProblem $bn
                    if ($np) { Say ("WARNING: " + $np) 'Yellow'; Confirm-Or-Exit ("Create '" + $bn + "' anyway?") $yes }
                    $from = (Get-Pending $false).Branch
                    $script:BrName = $bn
                    With-Sync { $r = Invoke-Dv @('branch', '-c', $script:BrName, '--no-checkout'); if ($r.Code -ne 0) { Fail ("dv branch failed: " + ($r.Lines -join ' ')) } }
                    Say ("Branch '" + $bn + "' created from '" + $from + "' (head). The workspace stays on '" + $from + "'. Switch: dvcl branch switch " + $bn) 'Green'
                }
                'switch' {
                    Assert-CanSwitch $bn $take
                    $script:BrName = $bn; $script:BrTake = $take
                    With-Sync { Switch-Branch $script:BrName $script:BrTake }
                }
                'delete' {
                    $why = Get-BranchDeleteProblem $bn ($argv -contains '--force')
                    if ($why) { Fail ("not deleted: " + $why) }
                    Confirm-Or-Exit ("Delete branch '" + $bn + "'?") $yes
                    $script:BrName = $bn
                    With-Sync { Remove-Branch $script:BrName }
                }
                default { Fail "usage: dvcl branch new <name>  |  dvcl branch switch <name> [--take]  |  dvcl branch delete <name> [--force]  (list: dvcl branches)" }
            }
        }

        'merge' {
            $from = [string]$argv[0]; if (-not $from -or $from -like '--*') { Fail "usage: dvcl merge <branch> [--into <branch>] [-y]" }
            $i = [Array]::IndexOf([string[]]$argv, '--into'); $into = $(if ($i -ge 0 -and $argv.Count -gt $i + 1) { [string]$argv[$i + 1] } else { '' })
            $cur = (Get-Pending $false).Branch
            # a branch named after another plus "-...": back into that one by default
            if (-not $into) { $par = Branch-Parent $from @(Get-Branches); if ($par -and $par -ine $cur) { $into = $par; Say ("'" + $from + "' was made from '" + $par + "' (its name): merging into '" + $par + "' (--into to choose)") 'Gray' } }
            $dest = $(if ($into) { $into } else { $cur })
            if ($dest -ieq $cur) {
                if (Find-UeEngine) { Fail "Unreal is open: close it first (the merge writes into this workspace)" }
                $pf = @(Get-OfflinePendingOrOnline)
                if ($pf.Count) { Fail ([string]$pf.Count + " pending file(s) in this workspace: submit or shelve them before merging into '" + $dest + "'") }
            }
            Say ("Merge '" + $from + "' into '" + $dest + "'. Conflicts are resolved in the Diversion app (dvcl merge-preview " + $from + " shows them first, in the browser).") 'Cyan'
            Confirm-Or-Exit ("Merge now?") $yes
            $script:MgArgs = @('merge', $from); if ($into) { $script:MgArgs += @('--into', $into) }
            if ($argv -contains '--delete') {
                Load-Db; $mcl = @($script:CLs | Where-Object { ([string]$_.branch) -ieq $from } | ForEach-Object { '#' + $_.id + ' ' + $_.name })
                if ($mcl.Count) { Fail ("--delete: dvcl changelists were made on '" + $from + "' (" + ($mcl -join ', ') + "): move their files first") }
                $script:MgArgs += '--delete-branch'; Say ("'" + $from + "' is deleted once the merge is done.") 'Gray'
            }
            With-Sync { $r = Invoke-Dv $script:MgArgs; if ($r.Code -ne 0) { Fail ("dv merge failed: " + ($r.Lines -join ' ')) } }
            Say ("Merged '" + $from + "' into '" + $dest + "'. Open merges with conflicts: dv merge -l, resolve them in the Diversion app.") 'Green'
        }

        'merge-preview' {
            $from = [string]$argv[0]; if (-not $from) { Fail "usage: dvcl merge-preview <branch> [--into <branch>]" }
            $a = @('merge-preview', $from); $i = [Array]::IndexOf([string[]]$argv, '--into'); if ($i -ge 0 -and $argv.Count -gt $i + 1) { $a += @('--target', [string]$argv[$i + 1]) }
            $r = Invoke-Dv $a; if ($r.Code -ne 0) { Fail ("dv merge-preview failed: " + ($r.Lines -join ' ')) }
            Say "Merge preview opened in the browser (Diversion)." 'Green'
        }

        'shelve' {
            $name = $argv[0]; if (-not $name) { Fail "usage: dvcl shelve <cl>" }
            if ((Get-CLItems (Current-Pending).Files $name).Count -eq 0) { Fail "no pending files in this changelist" }
            With-Sync { [void](Shelve-Items ($name + "_" + (Get-Date -Format 'yyyyMMdd-HHmm')) (Get-CLItems (Get-Pending).Files $name)) }
        }

        # Unreal's Shelve / Unshelve / Delete Shelved: <cl> [@listfile|file...] (no file = the whole changelist)
        'shelve-files' {
            $script:SfCl = Resolve-ClArg $argv[0]
            $want = Read-PathArgs @($argv | Select-Object -Skip 1)
            $script:SfSet = $(if ($want.Count) { Path-Set $want } else { $null })
            $pre = @(Get-CLItems (Current-Pending).Files $script:SfCl | Where-Object { $null -eq $script:SfSet -or $script:SfSet.Contains($_.Path) })
            if ($pre.Count -eq 0) { Fail "none of these files is pending in this changelist" }
            try {
                With-Sync {
                    $items = @(Get-CLItems (Get-Pending).Files $script:SfCl | Where-Object { $null -eq $script:SfSet -or $script:SfSet.Contains($_.Path) })
                    if ($items.Count -eq 0) { Fail "Diversion lists none of these files as changed" }
                    [void](Shelve-Items ($script:SfCl + '_' + (Get-Date -Format 'yyyyMMdd-HHmm')) $items)
                    try { Save-DvShelfCache @(Get-Shelves) } catch {}
                }
            } finally { Write-ShelvedFile (Current-ShelfMap) }
        }

        'unshelve-files' {
            $cl = Resolve-ClArg $argv[0]
            $want = Read-PathArgs @($argv | Select-Object -Skip 1)
            $left = $(if ($want.Count) { Path-Set $want } else { $null })
            $map = Current-ShelfMap
            $shs = @(@($map[$cl.ToLowerInvariant()]) | Where-Object { $_ } | Sort-Object { Shelf-Stamp $_ } -Descending)
            if ($shs.Count -eq 0) { Fail ("changelist '" + $cl + "' has no shelf") }
            $done = New-Object System.Collections.ArrayList
            # files with your own changes it overwrites: your versions copied first (Unreal asked already)
            $usPend = Path-Set @((Current-Pending).Files | ForEach-Object { $_.Path })
            try {
                # newest shelf first: a file shelved twice comes from the newest
                foreach ($sh in $shs) {
                    $take = @(@($sh.Files) | Where-Object { $_ -and ($null -eq $left -or $left.Contains($_.Path)) })
                    if ($take.Count -eq 0) { continue }
                    $paths = [string[]]@($take | ForEach-Object { $_.Path })
                    $ow = @($paths | Where-Object { $usPend.Contains($_) })
                    if ($ow.Count) { $bk = Backup-Files $ow 'unshelve'; if ($bk) { Say ("Your versions of " + $ow.Count + " file(s) copied to " + $bk) 'Gray' } }
                    if ($sh.Local) { Apply-LocalShelf $sh.Id $paths; foreach ($t in $take) { [void]$done.Add($t) } }
                    else {
                        $script:UsSh = $sh; $script:UsPaths = $paths; $script:UnDone = $null
                        With-Sync { $script:UnDone = Apply-DvShelf $script:UsSh $script:UsPaths }
                        foreach ($t in @($script:UnDone)) { if ($t) { [void]$done.Add($t) } }
                    }
                    if ($null -eq $left) { break }   # no file given: the newest shelf
                    foreach ($p in $paths) { [void]$left.Remove($p) }
                    if ($left.Count -eq 0) { break }
                }
                if ($cl -ine 'default' -and $done.Count) { Move-ToCL $cl @($done) }
                Say ("Unshelved " + $done.Count + " file(s) into '" + $cl + "'.") 'Green'
            } finally { try { Write-PendingFile (Current-Pending).Files } catch {}; Write-ShelvedFile (Current-ShelfMap) }
        }

        'delete-shelved' {
            $cl = Resolve-ClArg $argv[0]
            $want = Read-PathArgs @($argv | Select-Object -Skip 1)
            $set = $(if ($want.Count) { Path-Set $want } else { $null })
            $shs = @(@((Current-ShelfMap)[$cl.ToLowerInvariant()]) | Where-Object { $_ })
            $del = New-Object System.Collections.ArrayList
            foreach ($sh in $shs) {
                $paths = @(@($sh.Files) | Where-Object { $_ } | ForEach-Object { [string]$_.Path })
                if ($null -eq $set) { [void]$del.Add($sh); continue }
                $hit = @($paths | Where-Object { $set.Contains($_) }).Count
                if ($hit -eq 0) { continue }
                # a dvcl / Diversion shelf goes whole
                if ($hit -lt $paths.Count) { Fail ("shelf '" + $(if ($sh.Local) { $sh.Id } else { $sh.Name }) + "' holds " + $paths.Count + " files: a shelf is deleted whole, select all its files (or the Shelved Files line)") }
                [void]$del.Add($sh)
            }
            if ($del.Count -eq 0) { Fail "no shelf of this changelist holds these files" }
            Confirm-Or-Exit ("Delete " + $del.Count + " shelf(s) of '" + $cl + "'? Cannot be undone.") $yes
            try {
                foreach ($sh in $del) {
                    if ($sh.Local) { Delete-LocalShelf $sh.Id }
                    else { $script:DelShelf = $sh.Id; With-Sync { Delete-Shelf $script:DelShelf } }
                    Say ("Deleted shelf " + $(if ($sh.Local) { $sh.Id } else { $sh.Name }) + ".") 'Green'
                }
                if (@($del | Where-Object { -not $_.Local }).Count) { try { Save-DvShelfCache @(Get-Shelves) } catch {} }
            } finally { Write-ShelvedFile (Current-ShelfMap) }
        }

        'shelves' {
            # dv shelf / dv shelf show work with sync paused
            $sh = @(Get-LocalShelves) + @(Get-Shelves)
            if ($sh.Count -eq 0) { Say "No shelves." }
            foreach ($s in $sh) {
                if ($s.Local) { Say ("  local      " + $s.Id + "   (" + $s.Created + ")  -> " + (Shelf-ClName $s)) 'Cyan' }
                else {
                    $fl = Read-ShelfFiles $s.Id; if ($null -eq $fl) { $fl = Fetch-ShelfFiles $s.Id }
                    $s.Files = @($fl)
                    Say ("  diversion  " + $s.Name + "   (" + $s.Created + ")  -> " + (Shelf-ClName $s)) 'Cyan'
                }
                foreach ($f in @($s.Files)) { Say ("      {0}  {1}" -f (Kind-Letter $f.Kind), $f.Path) }
            }
        }

        # online for this only (stay offline stays on), then the offline record is taken again at the new commit
        'get' {
            $script:GetMode = ''; $script:GetList = @()
            if ($argv -contains '--take-incoming') { $script:GetMode = 'theirs' }
            if ($argv -contains '--keep-mine') {
                if ($script:GetMode) { Fail "--take-incoming or --keep-mine, not both" }
                $script:GetMode = 'mine'
                $lf = @($argv | Where-Object { ([string]$_).StartsWith('@') })
                if ($lf.Count) { $script:GetMode = 'list'; $script:GetList = Read-PathArgs $lf }
            }
            With-Sync {
                $st = Get-Pending $true
                $inc = @(Incoming-Detail $st.Commit)
                $cl = Get-Clashes $st.Files $inc
                if ($cl.Count -and -not $script:GetMode) {
                    Say ([string]$cl.Count + " file(s) changed both here and on the branch (nothing changed yet):") 'Yellow'
                    foreach ($c in $cl) { $o = Owner-Of $c.Path; Say ("   {0} here{1} | {2} on the branch: {3}, {4} ({5})  {6}" -f $c.Mine, $(if ($o) { ' in #' + $o.id + ' ' + $o.name } else { '' }), $c.Theirs.Kind, $c.Theirs.Author, $c.Theirs.Date, $c.Theirs.Commit, $c.Path) }
                    Fail ("choose which version they keep: dvcl get --take-incoming (the branch's) | dvcl get --keep-mine (yours) | dvcl get --keep-mine @list (yours for the files listed). Your versions are copied to .dvcl\get-backup first either way.")
                }
                $bk = ''
                if ($cl.Count) {
                    $bk = Backup-Files @($cl | ForEach-Object { $_.Path }) 'get'
                    if ($bk) { Say ("Your versions of the " + $cl.Count + " file(s) changed on both sides copied to " + $bk) 'Gray' }
                }
                $mine = @()
                if ($script:GetMode -eq 'mine') { $mine = @($cl | ForEach-Object { $_.Path }) }
                elseif ($script:GetMode -eq 'list') {
                    $ls = Path-Set $script:GetList
                    $mine = @($cl | Where-Object { $ls.Contains($_.Path) } | ForEach-Object { $_.Path })
                    $miss = @($script:GetList | Where-Object { $p0 = $_; -not @($cl | Where-Object { $_.Path -ieq $p0 }).Count })
                    if ($miss.Count) { Say ("   " + $miss.Count + " listed file(s) are not changed on both sides (left as they are): " + $miss[0] + $(if ($miss.Count -gt 1) { ', ...' } else { '' })) 'Yellow' }
                }
                Get-LatestResolved $cl $mine $bk
                Refresh-Record
            }
        }
        'record' { With-Sync { Refresh-Record } }

        'sync' {
            $a = ([string]$argv[0]).ToLowerInvariant()
            if ($a -in 'on', 'resume' -and (Safety-On)) { Fail "stay offline is on: dvcl goes online only for an action and pauses after it (dvcl safety off to keep sync on)" }
            if ($a -in 'on', 'resume') { Set-Sync $true } elseif ($a -in 'off', 'pause') { Set-Sync $false } else { Fail "usage: dvcl sync on|off" }
        }

        'clean' {
            $st = Get-Pending $false
            if ($st.Paused -or (Test-OfflineFlag)) { $cf = Get-OfflinePending } else { $cf = (Get-Pending $true).Files }
            # folder entries first: else they look not pending and would be removed with their files' place
            foreach ($l in (Fix-FolderEntries $cf ([string]$argv[0]))) { Say ('Folder entries turned into files: ' + $l) 'Yellow' }
            [void](Clean-Stale $cf ([string]$argv[0]) $false)
        }

        'fix-folders' {
            $dry = $argv -contains '--dry'
            $only = [string](@($argv | Where-Object { $_ -ne '--dry' }) | Select-Object -First 1)
            if ($only -and -not (Find-CL $only)) { Fail ("no changelist '" + $only + "'") }
            $fl = Fix-FolderEntries (Current-Pending).Files $only $dry
            if ($fl.Count -eq 0) { Say "No folder entries: every changelist holds files only." 'Green' }
            foreach ($l in $fl) { Say ($(if ($dry) { 'Would change ' } else { 'Changed ' }) + $l) $(if ($dry) { 'Cyan' } else { 'Green' }) }
        }

        'recover' {
            $st = Get-Pending
            if ($st.Paused) { Fail "sync is paused: resume it first (dvcl sync on), then run recover" }
            [void](Recover-Pruned $st.Files)
            Show-List $st.Files
        }

        'history' {
            if (-not $argv[0]) { Fail "usage: dvcl history <file>" }
            foreach ($l in (Get-History (Norm $argv[0]))) { Say $l }
        }

        { $_ -in 'lock', 'unlock' } {
            if ($argv.Count -eq 0) { Fail ("usage: dvcl " + $cmd + " <file...>") }
            Lock-Paths @($argv | ForEach-Object { Norm $_ }) ($cmd -eq 'lock')
        }

        'locks' { $l = Get-Locks; if ($l.Count -eq 0) { Say "No locks." } else { foreach ($x in $l) { Say $x } } }

        'folder' {
            $a = ([string]$argv[0]).ToLowerInvariant()
            if (-not $argv[1] -or $a -notin 'on', 'off') { Fail "usage: dvcl folder on|off <folder>" }
            Set-FolderSync $argv[1] ($a -eq 'on')
        }

        'unshelve' {
            if (-not $argv[0]) { Fail "usage: dvcl unshelve <shelf name or id> [<cl>]" }
            $loc = @(Get-LocalShelves | Where-Object { $_.Id -ieq $argv[0] })
            # files with your own changes it overwrites: asked, then your versions copied first
            $script:UnYes = $yes
            $guard = {
                param([string[]]$paths)
                $m = Mine-Overwritten $paths
                if ($m.Count -eq 0) { return }
                foreach ($x in ($m | Select-Object -First 12)) { Say ("   " + $x) }
                if ($m.Count -gt 12) { Say ("   ... and " + ($m.Count - 12) + " more") }
                Confirm-Or-Exit ("Unshelving overwrites these " + $m.Count + " file(s) that have your own changes (yours are copied to .dvcl\get-backup first). Go on?") $script:UnYes
                $bk = Backup-Files $m 'unshelve'; if ($bk) { Say ("Your versions copied to " + $bk) 'Gray' }
            }
            if ($loc.Count) { $sh = $loc[0]; & $guard @($sh.Files | ForEach-Object { $_.Path }); Apply-LocalShelf $sh.Id; $done = @($sh.Files) }
            else {
                $sh = @(Get-Shelves | Where-Object { $_.Id -ieq $argv[0] -or $_.Name -ieq $argv[0] })
                if ($sh.Count -eq 0) { Fail ("no shelf '" + $argv[0] + "' (dvcl shelves)") }
                $sh = $sh[0]; $script:UnDone = $null
                $sf = Read-ShelfFiles $sh.Id; if ($null -eq $sf) { $sf = Fetch-ShelfFiles $sh.Id }
                if ($sf) { & $guard @($sf | ForEach-Object { $_.Path }) }
                With-Sync { $script:UnDone = Apply-DvShelf $sh $null }
                $done = @($script:UnDone)
            }
            $to = $(if ($argv[1]) { [string]$argv[1] } else { Shelf-ClName $sh }); $tc = Find-CL $to; if ($tc) { $to = $tc.name }
            if ($to -ine 'default' -and $done.Count) { Move-ToCL $to $done }
        }

        default { Write-Host ("Unknown command '" + $cmd + "'.") -ForegroundColor Red; Show-Help; exit 1 }
    }
} catch {
    Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
