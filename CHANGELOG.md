# Changelog

Versions follow [semver](https://semver.org). Tags: `vX.Y.Z`.

## 0.42.0 - 2026-12-24

- Workspaces panel: your workspaces of the repository, one row each in its own color: branch, commit, how many commits it is behind, its pending files per changelist, when its dvcl last looked. Below, the changelists with pending files (All / Mine / Others, or the row you select) and their files, read only. Right-click a row: its name and color.
- The other workspaces' pending changelists come through a folder synced between your computers (Google Drive, OneDrive, Dropbox, a network share): Workspaces > Shared folder..., or `dvcl share <folder>`, the same one on each. Each dvcl keeps one small file there about its own workspace. Diversion itself only gives the other workspaces' name and branch. Off until you pick a folder; `dvcl share off` stops it.
- Status bar: how far behind its branch your workspace is, and each other workspace in its color (pending files, behind, last seen). Click: the panel.
- `dvcl workspaces [-v]`: the same on the command line (`-v`: the files); `dvcl workspaces name <workspace> <name>`.
- While Diversion is syncing (an action of yours, or another dvcl online) the window keeps your changelists on screen: before, the list was empty until the sync was done. The upload's progress is said in the bar.
- A `dv` command that ends but leaves a program running behind it (Diversion's agent) no longer holds dvcl until that one ends.
- The window asks Diversion much less while it syncs, and files the ignore rules hide (logs written all day) no longer refresh the list.
- Fixed: the Update button took git's normal messages for an error and stopped, and could not go over local changes in dvcl's own folder. It now lists those and offers to set them aside (git stash, nothing lost), then updates. When a newer version is already on disk it offers to restart the window.

## 0.41.1 - 2026-12-24

- Fixed: every submit was refused ("1 file(s) changed on the branch (:  by , )") when nothing on the branch was newer (0.40.0, 0.41.0).
- Faster: an online status with many new folders took 3 to 8 minutes, 4 to 6 times in a submit. A folder Diversion lists with its files is not walked any more, a folder inside another one is walked with it, and the walk is one scan of the workspace.
- A file saved while a submit or a record runs stays in the list (kept as changed): before, it could drop out of it without a word.
- A pending new file removed again is gone from the list, not shown as deleted.
- A deleted folder is listed as its deleted files: a submit sends the ones chosen, not everything under the folder.
- Waiting for the upload: a status that fails or does not answer is asked again (up to 8 times, 3 minutes each) with sync left on. One network drop no longer ends the submit.
- `dvcl submit <cl1> <cl2> ... -y`: online once, one commit each in the order given, the offline record once at the end; it stops at the first that fails and says which went in.

## 0.41.0 - 2026-12-21

- Branch delete: `dvcl branch delete <name>`, and right-click a branch in Branches (also: switch to it, merge it into the current one). Refused on the current branch, with a workspace on it or with dvcl changelists made on it. A branch that is not merged is refused (`--force`) or asked again in the window.
- `dvcl merge <branch> --delete` deletes the branch once merged. A branch named `<parent>-...` merges into `<parent>` by default when that branch exists.
- Branch names: a workspace can have a naming rule (`.dvcl\branch-rule.txt`: a regular expression, then what it means). A new branch name that breaks it is warned and asked (command line and window).
- Submit preview (command line): the files of the submit that are locked, and who holds the lock.
- `tools\job.ps1 <action>` runs one test action without the dev watcher (same results in `_run`).

## 0.40.0 - 2026-12-21

- Get latest when files you changed were changed on the branch too: you choose, per file, the branch's version or yours (window: a list with all / selected / double-click; command line: `dvcl get` stops and lists them, then `--take-incoming`, `--keep-mine`, or `--keep-mine @list`). Your versions are copied to `.dvcl\get-backup` first, whatever you choose. Before, Diversion stopped with a merge to resolve on its site.
- Never offline in the middle of a download: going offline waits until Diversion has downloaded the branch's files (window up to 5 minutes, then the stay-offline timer pauses after it; command line up to 60), and the stay-offline pause waits too. Pausing mid-download left files half updated.
- A submit is refused when one of its files changed on the branch after your workspace's commit: get latest first.
- A submit shows the size it adds to the history and the files over 50 MB (window: under the file list).
- Unshelve over files you changed: your versions are copied to `.dvcl\get-backup` first (window, command line and Unreal); `dvcl unshelve` asks first (`-y` to skip).
- [What dvcl does when...](docs/situations.md): every situation (get latest, submit, changelists, offline, branches) and what is planned.

## 0.39.1 - 2026-12-21

- Changelists hold files only. Diversion lists a new folder as one entry; dvcl now lists the files under it (the ignore rules applied), online and offline. A changelist entry that was a folder made a submit commit everything under it, files other changelists held included.
- `dvcl add` / `move` through a folder or a wildcard take only unassigned files; a file another changelist holds stays there and is counted ("3 file(s) left in #69 ..."). A file named exactly (path, #number, Unreal's list) is moved as before; `--take` takes them all.
- Folder entries left by older versions: `dvcl fix-folders [cl] [--dry]` turns them into their pending files (files of other changelists stay there). `dvcl clean` and `dvcl add` do it first. `dvcl submit` refuses a changelist that still holds one and says what to run.
- A split submit whose last part finds nothing left to commit is no longer an error.
- `dvcl submit` / `submit-files` take the offline record again after the submit, once Diversion shows the new commit (the list could warn that the record was one commit behind).
- `dvcl <command> --help` shows the help (it created a changelist named "--help"); a changelist name cannot start with "-".

## 0.39.0 - 2026-11-28

- File state everywhere (Local, Depot, Changelists, commit files): grey icons with a soft badge for the change (new, modified, deleted, renamed, conflict) and C = in a changelist with no change (same as depot), plus small marks: padlock = locked, amber arrow = newer on the branch (Get latest), box = shelved.
- Rest the mouse ~1 s on a file (not on every pass; it hides as soon as the mouse moves on): a card with its state, changelist ([branch]), lock and who, the newer commit on the branch (who, when, what), the shelves holding it, its last commit and its size / date on disk. Commit file lists show the file as it stands now.
- Locks are read in the background (at start, every 10 minutes, after a lock change) and kept for offline; newer files are listed in the background when the branch has new commits.

## 0.38.0 - 2026-11-28

- Offline record: `dvcl record` (window: Tools > Refresh offline record) takes it again from Diversion, online for this only; stay offline stays on. `dvcl status` and the window warn when the record was taken at another commit than the workspace's (false changes in the list).
- `dvcl get`: goes online for this only (it failed on a paused workspace), "already up to date" is not an error, and the offline record is taken again after it (window too).
- Branch switch: Diversion's "load a saved shelf?" question no longer counts as a failure; the result is still checked.
- From a script: a command that needs a yes now fails without `-y` (exit code 2) instead of printing "Cancelled." and succeeding; a "no" also exits with 2.
- Deleting a changelist that still has shelves is refused (the shelves would bring it back).

## 0.37.1 - 2026-11-21

- State bar: the branch the workspace is on shows as a pill tinted with the branch's color (grey for main), branch icon + name; then its commit. Branch colors softer.

## 0.37.0 - 2026-11-21

- Changelists grouped by branch: default, then the ones of the branch the workspace is on, then the other branches'. Each row: "#12  [branch]  name" in bold, the description in regular text, then the counts.
- Icons grey again (no branch colors); only the state badges have color, softer than before. The state bar shows a grey branch icon.
- The branch is known before the list is drawn (the first list of a session showed no [branch]).

## 0.36.0 - 2026-11-21

- State bar redesigned: a grey section of its own (no more colored background). The connection shows as an icon + OFFLINE / ONLINE / BUSY / NO DIVERSION; hovering shows what a click does (CONNECT / DISCONNECT / RETRY) with the icon of the result. Then the branch the workspace is on, with its color chip.
- Changelists: the list keeps its normal background; each changelist icon takes its branch's color (main stays grey).
- Get latest: warns first when incoming files also have your own changes (Diversion would merge them or mark conflicts).
- Exit while an action runs asks first (sync could stay online).
- Faster: pending list built about 2x faster (657 files: 1.9 s to 1.1 s); offline scan 3 s to under 1 s on a real workspace.

## 0.35.0 - 2026-11-21

- Branches panel refreshes by itself (in the background): when shown, after a branch change, every 5 minutes; the last list shows at once when the window opens.
- Submitted: the last list read shows at once when the window opens, then it is read again.

## 0.34.0 - 2026-11-21

- Branch switch: a checklist first (Unreal closed, no pending file, no other dvcl working online, editors that may hold workspace files); Switch is enabled only when nothing blocks, "Check again" after closing things.
- Branch switch: once online, Diversion's own pending list must be empty too, else nothing is switched; after the switch dvcl checks the workspace is on the branch and reports anything left pending.
- Status bar: this workspace's name ("name @ computer").

## 0.33.1 - 2026-11-21

- Branches panel: "Workspaces on it" column, which of your workspaces (this computer, your others) is on each branch.

## 0.33.0 - 2026-11-21

- Lists (Submitted, History, Branches, graph): right-click a column header to choose the columns shown; remembered.
- Submitted / History: Workspace column. dvcl adds the workspace ("name @ computer") as the last line of each description it submits; Diversion itself does not record it. Older commits stay blank.
- Unreal (dvcl link 8): Shelve Files, Unshelve and Delete Shelved Files in the Changelists window; each changelist shows its shelved files. New commands `shelve-files`, `unshelve-files`, `delete-shelved`.
- Faster: offline scan about 3.5x faster (name-only ignore rules tested without a regex), pending list built in one pass.
- Branches panel: one row per branch (all branches were shown on one row).
- `submit-files`: a file inside a new folder (Diversion lists only the folder) can be submitted alone.
- Dev watcher: `timings`, `bench` (where the time goes on the real workspace), `probe` shows a commit's details.

## 0.32.0 - 2026-11-21

- Branches panel: a small history graph under the branch list. The workspace's last 80 commits, newest first, each as a dot on the lane of the branch it was made on (current branch = first lane, grey for main, one color per job branch); a job branch's lane runs from its first to its last commit and joins the main lane at both ends. Columns: commit, branch, date, author, description.
- Dev watcher: actions are read again at every request; close-unreal (asks the editor to quit, refused while it has unsaved changes, never killed), open-unreal, link (close, build, reopen), probe.

## 0.31.0 - 2026-11-21

- Branch always in sight: the window title (and so the taskbar) starts with it: `dvcl [main] - <workspace>`. On a job branch the changelist list takes a soft color of its own (one per branch name, none on main), and the Branch menu, the amber BRANCH tag and the changelists of other branches say it too.
- Branches panel (bottom, next to Log and History): one row per branch with its head commit (number, date, description) and the dvcl changelists made on it; current one bold, rows in their branch color. Refresh lists them (Diversion, a few seconds per branch); double-click a row to switch to it (same checks as Branch > Switch to...).
- Dev: `dev-watch.cmd` starts a watcher that runs only listed actions (test, full, link, restart, release) on request and writes a short result digest (`_run\`, never published).

## 0.30.1 - 2026-11-21

- Window: a Branch menu in the toolbar shows the current branch (Branch: main) with Switch to..., New branch... and Merge a branch into this one...; the title always shows the branch. Same rules as the command line (no switch with pending files or with Unreal open).
- `dvcl branches` lists the branches from `dv branch` (0.30.0 used `dv checkout`, which needs a branch name).

## 0.30.0 - 2026-11-21

- Branches (job branches merged into main later): `dvcl branches` lists them (current first), `dvcl branch new <name>` creates one from the current branch's head (the workspace stays put), `dvcl branch switch <name>` switches the workspace: refused while files are pending (says how many per changelist; submit or shelve them, or `--take` to carry them over on purpose) and while Unreal is open. `dvcl merge <branch> [--into <branch>]` merges (conflicts are resolved in the Diversion app), `dvcl merge-preview <branch>` opens Diversion's preview in the browser. Online only for that action, as always.
- Each changelist remembers the branch it was made on; submitting it from another branch is refused (window and command line). The window shows a job branch in its title and as an amber BRANCH tag; changelists of another branch say so.

## 0.29.1 - 2026-11-21

- Unreal Changelists window: a selected changelist or file stays selected (the dvcl link rebuilt its changelist objects every few seconds, Unreal took them for new rows). Routine status refreshes reread dvcl's files only when they changed. dvcl link 7: update the link once (Tools > Unreal link > Update, Unreal closed).

## 0.29.0 - 2026-11-21

- Unreal revision control "dvcl" (dvcl link 6): dvcl's changelists in Unreal's Changelists window (Window > Revision Control > Changelists): #number, name, description, their files. New, delete, edit description, move files between changelists, submit a changelist and revert files from there; dvcl and Unreal stay in step (both read .dvcl\changelists.json). Update the link once (Tools > Unreal link > Update, Unreal closed).
- Unreal: deleting an asset no longer goes online to "revert" it first (Unreal reverts before deleting; unchanged and new files have nothing to revert, so the delete is instant again). Submit Content refuses files from several changelists (submit one changelist at a time).
- Command line: `dvcl new @file`, `dvcl desc <cl> @file`, `dvcl submit default @file`: text from a file; `dvcl add <cl> @list`, `dvcl remove @list`: files from a list (used by Unreal).

## 0.28.0 - 2026-11-18

- Unreal revision control "dvcl" (dvcl link 5): Revert and Submit Content work from Unreal (Content Browser right-click, Revision Control menu). They run dvcl's command line (new commands `dvcl revert-files`, `dvcl submit-files @list @message`), online for that action only, with a progress dialog showing dvcl's steps. New files are not revertable (delete them). Update the link once (Tools > Unreal link > Update, Unreal closed).
- Another dvcl online for its own action (an agent's submit, another window): the window says so in the mode bar (what, since when), and no dvcl pauses sync under it; the one that turned sync on pauses it when done. The online mark (.dvcl\online.json) now records what and since when.

## 0.27.0 - 2026-11-17

- Unreal revision control "dvcl" (dvcl link 4, phase 1): pick dvcl as the provider in Unreal (Revision Control > Connect). The Content Browser (tile view, or the Revision Control column in list view) and World Partition actors show dvcl's states (modified, added, deleted; changelist in the tooltip), offline, no login, no Check Out window (every file counts as checked out: Diversion has no locks). States follow the dvcl window (.dvcl\pending.tsv). Check in, revert and get latest stay in dvcl for now. Update the link once (Tools > Unreal link > Update, Unreal closed).
- Offline view: "!" lines of .dvignore / .gitignore are honoured like Diversion does (a file brought back inside a hidden folder is listed again); * stays inside one folder name, ** crosses folders. Before, such files were missing from the offline list and only showed while online.
- Offline view: a pause in the middle of an upload no longer loses the pending files dvcl knew (the list read without waiting is completed with them). A submit whose upload was cut by a pause says so and commits nothing.
- Offline view: a file that is only hidden by the ignore rules now (still on disk) is never listed as deleted.
- Submit (command line) waits for big uploads: it polls Diversion every 15 s while files are still compressing / uploading (progress in the log, up to 5 h), then submits. Meanwhile its online mark stays fresh, so a dvcl window or another command does not pause sync under it (the window does the same during its own long online actions).
- Stay offline pauses sync left on by another dvcl only when that dvcl stopped, or its online mark is more than 90 min old (was 30 min from the start: big uploads were cut).

## 0.26.0 - 2026-11-17

- Taskbar shows dvcl's icon (own app id), not PowerShell's.
- uninstall.cmd: closes dvcl, removes the shortcuts and dvcl.exe, asks before removing your settings (workspaces keep their changelists). Tools > Unreal link > Remove.
- Report bug: a report file on the desktop (version, Windows, PowerShell, dv, dvcl's own log lines; your folders, user, PC, e-mail and Diversion ids replaced), shown in Explorer, and a GitHub issue opened with the summary to attach it.

## 0.25.0 - 2026-11-17

- First run on a new PC: dvcl asks for your Diversion workspace (lists the ones found on the PC, or Browse) and checks it with Diversion before using it. A folder Diversion does not know is refused instead of being scanned (a new PC could hang on "Scanning folder": the user folder's .diversion settings folder was taken for a workspace). Repo... opens the same choice.
- install.cmd says when the Diversion dv command is missing and opens dvcl at the end. README: install steps.

## 0.24.1 - 2026-11-17

- Unreal link installed as an installed engine plugin (Engine\Plugins\Marketplace\DvclLink, prebuilt, on by default): in Engine\Plugins it broke C++ project builds. Tools > Unreal link shows "old place" and Update moves it. tests\check-build.ps1 builds a project's editor target to check.

## 0.24.0 - 2026-11-16

- Stay offline (Tools, on by default): sync is on only during an action (submit, shelve, revert, unshelve, get latest) and never left on. A dvcl that stopped while online (killed, crashed), sync on for more than 30 min, or sync turned on elsewhere: the window pauses it within 15 s, any dvcl command pauses it first. "Go online" is hidden while it is on. Command line: `dvcl safety on|off`.
- Command line: `dvcl submit` works offline (online for the submit only, then offline again, as the window does); `dvcl shelf delete <shelf>`.

## 0.23.1 - 2026-11-16

- Fix: the window could freeze while files changed a lot (every file event went through the window). The folder watcher now filters events on its own thread; the window only asks once a second whether something changed, and refreshes at most every 10 s. The log says which file triggered a refresh.

## 0.23.0 - 2026-11-16

- Up to date by itself: files saved, added, deleted or renamed in the workspace (Unreal, Explorer) refresh the list 2 s after the last change, in the background: no lock, the tree is redrawn only if the list changed. Unreal's busy folders (Saved, Intermediate, DerivedDataCache) are left out.
- Icons in grey; only the state badge is colored.
- Icon legend: hover the Changelists tab (no header row above the list).

## 0.22.0 - 2026-11-16

- Changelists easier to read: one text grey for every file (no color per state; the icon shows it), file name first with its folder after in a dimmer grey (full path in the tooltip), changelist counts dimmer, a little more space between rows.
- Clearer state icons: page with a folded corner, colored badge with a dark ring (green + added, blue dot modified, red x deleted, orange arrow renamed).

## 0.21.0 - 2026-11-16

- OFPA files (Unreal one-file-per-actor, __ExternalActors__ / __ExternalObjects__): one line per level in changelists and shelves, with the file count by kind. Click, Ctrl / Shift+click, drag, move, revert, shelve, submit and unshelve act on all its files. View > "OFPA files: one line per level" (on by default, remembered).

## 0.20.1 - 2026-11-15

- Marked experimental (window title, tray, README, site), with a feedback link (GitHub issues).

## 0.20.0 - 2026-11-15

- Tools > Unreal link: shows the engine, whether the dvcl link plugin is installed and up to date, and whether the open editor answers. Install / Update from there (builds it for the engine with progress in the state bar, Unreal closed). The engine is remembered from the last time Unreal was open, or chosen by hand.

## 0.19.0 - 2026-11-14

- No popup, no lock screen: an action shows in the state bar with its current step (steps in the log). The window keeps working while Diversion and Unreal answer (repaint, scroll, browse the trees, panels and log); only other actions are refused until it is done (toolbar off, menus and drops say wait).
- The window remembers how it was: place, size, maximized, panels, theme, open shelves and closed changelists. Saved within 3 s of a change, so an update or a crash keeps it.

## 0.18.0 - 2026-11-14

- Action popup: a small window over dvcl, which stays visible behind it but locked, instead of covering it.
- Faster: revert uses the list Diversion gave when going online (no second sync wait); after an unshelve of the whole shelf, going offline reuses the sync wait just done.

## 0.17.1 - 2026-11-14

- Unshelve from Diversion waits until Diversion reports its sync done (files on disk) instead of a fixed 3 s pause, so Unreal always reloads the new versions. Files Unreal had loaded are also compared by content.

## 0.17.0 - 2026-11-14

- Faster actions: no extra Diversion calls while an action runs (shelf list and branch head read once after it); Unreal reloads only the files whose content changed (a partial unshelve no longer reloads the whole shelf); right after dvcl pauses sync, the pending list comes from Diversion instead of a full folder scan.

## 0.16.0 - 2026-11-14

- Actions (unshelve, revert, shelve, submit, get latest, delete shelf, online / offline) run under one card over the window: the window is locked meanwhile (no misclick, no second action, no shortcut keys), the card shows each step as it runs, and the window is drawn once when the action is done (no more jumping).

## 0.15.0 - 2026-11-14

- Unreal link 3: levels used as level instances (Unreal loads them as a temporary copy under another name) are let go of and the instances reload, so unshelve / revert of such a level works with Unreal open. Update once: close Unreal, ue\install.cmd, open Unreal.
- Unreal reloads right after the files are written, before sync is paused again (shorter time with assets released).
- ue\install.cmd finds the engine with Unreal closed too (Epic launcher list).
- tests\diag-hold.ps1: which program holds a file, and what Unreal loaded under its name (read-only).

## 0.14.1 - 2026-11-14

- Unshelve asks about overwriting before Unreal lets go of the files (answering No left them released, not reloaded). If a file stays held, Unreal takes back the ones it let go of.

## 0.14.0 - 2026-11-14

- Unreal link: revert, unshelve and get latest no longer need Unreal closed or restarted. dvcl asks the open editor to let go of the files, writes them, then the editor reloads them (as Unreal's own revision control does). Assets with unsaved changes in Unreal stop the action, nothing changed. Needs the dvcl link plugin once: ue\install.cmd (builds it for your engine), then restart Unreal once.
- Shelf menu: "Move N checked-out file(s) from #X to #Y" when shelved files are checked out in another changelist (the clicked / selected shelved files, else the whole shelf; one line per changelist).

## 0.13.1 - 2026-11-14

- Revert / unshelve check first whether Unreal (or any program) holds a file open: if so they stop at once with the list, without going online.

## 0.13.0 - 2026-11-14

- Shelves like changelists: every shelf sits under its changelist with its files listed, also offline (read once, kept). Unshelve into any changelist: right-click Unshelve into, or drag the shelf or some of its files onto a changelist; selected files only works for Diversion shelves too (the shelf's other files are left as they were).
- Shelve = Diversion shelf of the selected files or the changelist, no name to type. Diversion needs sync for it: on for this only, then off again. Same for revert and unshelve; nothing else is sent or fetched.
- Revert: no backup shelf any more (your versions are copied to .dvcl\revert-backup on this PC). Files Unreal (or any program) holds open are not touched and are reported; a file Diversion could not write is reported and stays pending (it was shown as reverted).
- Unshelve asks only when it would overwrite your own changes.

## 0.12.0 - 2026-11-13

- Submit of any size: all pending files = one Diversion commit; otherwise, beyond the command-line limit, several commits "(part i/n)", said in the output. No more "command line too long".
- Offline (sync off), add / remove match against dvcl's folder scan: wildcards work as online.
- Any text in arguments: dvcl.cmd hands its whole line to dvcl, so ( ) & , ; : - and quotes arrive as typed. `dvcl args ...` shows what dvcl received.

## 0.11.1 - 2026-11-13

- Shelved files can be selected too (click, Ctrl, Shift). Right-click: Unshelve the selected files (local shelves) or all.

## 0.11.0 - 2026-11-12

- Changelists: no more tick boxes. Select like Explorer: click, Ctrl+click, Shift+click, Ctrl+A, Esc; drag the selection onto a changelist. Clicking a changelist = all its files.
- Shelves: zipped-folder icon.
- Click on empty space: nothing selected. Trees repaint without flicker.

## 0.10.2 - 2026-11-12

- Dark theme: the selection of an unfocused tree or list is dark (was white).
- History: "Follow" no longer cut.

## 0.10.1 - 2026-11-12

- Commit files: a description starting with "A ", "M "... is no longer read as a file.
- tests\check-dv.ps1: checks dvcl's reading of a real workspace's commits (read-only).
- Screenshot: dark theme, History panel.

## 0.10.0 - 2026-11-12

- Panels you arrange: Local, Depot, Changelists, Submitted, History and Log are tabs. Drag a tab onto another panel (tabs), to a window edge, or out of the window (its own window). Right-click a tab: Move to, New window, Reset layout. Toolbar View: bring a panel to front. Layout is remembered.
- Submitted: the branch's commits, newest first (local time); commits not in your workspace yet are highlighted (Get latest). Pick one: its files. Filter, More, optional path.
- History: commits of a file or folder; follows what you select while it is on screen. File menu: show in trees, history, diff with your workspace.

## 0.9.1 - 2026-11-11

- A dvcl left running in the notification area restarts on the new version when opened after an update.
- Dark theme: dark expand arrows and path tooltips in the changelist view (no light +/- boxes).

## 0.9.0 - 2026-11-11

- Changelists have numbers (#1, #2...), never reused; existing ones get theirs on first start. Command line accepts them: `dvcl submit 12`.
- Added files show green, edited files plain white (dark) / black (light).
- Find: drop a file (from a tree, a changelist or Windows Explorer) on Local or Depot to show it there. Menus: Show in Local tree / Show in Depot tree.
- Small site: https://mapmodelers.github.io/dvcl/

## 0.8.0 - 2026-11-11

- Closing the window keeps dvcl in the notification area; click the icon to open, right-click > Exit to quit. Launching dvcl again brings back the running window (one per workspace).
- Dark theme is the default. No more light outlines: dark toolbars, menus, scrollbars, borders and title bar.

## 0.7.1 - 2026-11-11

- Offline folder scan compiled (C#, built once into %LOCALAPPDATA%\dvcl): about 10x faster; same rules, PowerShell scan kept as fallback.

## 0.7.0 - 2026-11-11

- Dark theme (toolbar: Dark / Light), remembered.
- Several users of one workspace (dvcl windows, command line, agents): every change re-reads the changelists first, so nobody's edits are overwritten; outside changes show within 2 s.
- Refresh keeps the selected and checked files.

## 0.6.1 - 2026-11-11

- Shelf rows read "Shelved files (n)" (shelf name in the tooltip).
- Shelf menu: move its files that are still pending elsewhere into its changelist.

## 0.6.0 - 2026-11-11

- Shelves belong to changelists and show under them in the main view (local or Diversion). A changelist can hold pending files, shelves, or both.
- Unshelve puts the files back into the shelf's changelist. A changelist with shelves cannot be deleted.
- Diversion shelves are listed online in the background and kept for offline display.

## 0.5.2 - 2026-11-11

- Fix: Shelves dialog failed with two or more local shelves.
- README shorter, new screenshot (made by tests/screenshot.ps1 from a demo project).

## 0.5.1 - 2026-11-10

- Faster launch offline: Diversion is not asked (its first answer took ~20 s); branch and commit come from the last online read.
- Depot list saved per commit: no dv ls (15-40 s) while the commit is the same; when it changes, it loads without locking the window.

## 0.5.0 - 2026-11-10

- State bar: OFFLINE / ONLINE / BUSY / NO DIVERSION, one switch button, branch state.
- Submit, get latest, revert, locks: go online alone, then back offline.
- Window locked with progress while loading or working.
- Local | Depot | Changelists side by side. Depot list cached per commit.
- State icons + legend.
- Ctrl+Shift+S: show in Explorer.
- Shorter texts.

## 0.4.0 - 2026-11-10

- Faster start: the window opens at once; Diversion status and the depot list load in the background. The status no longer waits for Diversion to finish syncing (it updates by itself until sync is done). Submit, shelve and revert still wait, so they work on the complete list.
- Get latest shows when the branch has new commits.
- Locks: lock / unlock from any tree, Locks list. Command line: `lock`, `unlock`, `locks`.
- Per-folder download (Diversion selective sync) from the Local / Depot trees; folders not on this PC show greyed. Command line: `folder on|off`.
- Log panel shows actions and errors only. Long changelists list their first 1500 files.
- Offline mode: Sync > Go offline pauses Diversion sync; dvcl records the folder and finds your edits by scanning it (honours .dvignore). Changelists keep working; shelve makes a local copy (.dvcl\shelves, unshelve from Shelves). Submit, revert, get latest and locks go online for that action only (dvcl waits for the upload), then back offline. Also used when Diversion does not answer.

## 0.3.0 - 2026-11-10

- One window: Local and Depot trees next to the pending changelists.
- Path bar on each tree: paste a path, Enter goes to it. Copy, Explorer.
- Drag a file or folder from the trees onto a changelist to move its pending files.
- Get latest. Sync menu: resume / pause. Yellow bar while sync is paused.
- Changelist entries are never dropped automatically. Entries no longer pending show greyed; remove them from the changelist menu or Tools.
- Fix: 0.2 emptied changelists while Diversion sync was paused. Tools > Recover entries lost by dvcl 0.2 restores them (`dvcl recover`).
- File history (last 50 commits).
- Command line: `get`, `sync on|off`, `clean`, `recover`, `history`.

## 0.2.0

- Local and Depot trees, multi-select, installer, update, bug report.

## 0.1.0

- Changelists for Diversion: command line and interface.
