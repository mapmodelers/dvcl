# What dvcl does when...

What happens in each situation, so nothing is a surprise and nothing of yours is lost. "Window" is dvcl's
window, "command line" is `dvcl ...`. Planned items are at the end.

## Getting latest

| Situation | What dvcl does |
|---|---|
| Nothing new on the branch | "Already up to date". Nothing changes. |
| New commits, none of them touches a file you changed | The files update. Window, with the Unreal link: the editor releases them first and reloads them after; without it, a file the editor holds open stops the update before anything changes (save and close Unreal). |
| Files you changed were changed on the branch too | Nothing changes until you choose, per file, the branch's version or yours. Your versions of all of them are copied to `.dvcl\get-backup` first, whatever you choose (the 20 newest backups are kept). A file that keeps yours stays pending: your next submit puts it on top of the branch's. Window: a list with "All branch's", "All yours", per selection or double-click. Command line: `dvcl get` stops and lists them, then `dvcl get --take-incoming`, `dvcl get --keep-mine`, or `dvcl get --keep-mine @list` (yours for the listed files, the branch's for the rest). |
| The branch deleted a file you changed, or you deleted a file the branch changed | The same choice. "Yours" keeps your file, or keeps it deleted. |
| Diversion stops the update anyway (a file changed between the check and the update) | Nothing of yours is lost. The message says how to choose, and gives Diversion's page for the merge (there "Current" is yours, "Incoming" the branch's). |
| Diversion is still downloading the branch's files | dvcl does not go offline in the middle of it (that leaves files half updated). Window: it waits up to 5 minutes, then stays online and the stay-offline timer pauses after the download. Command line: it waits up to 60 minutes. |

## Submitting

| Situation | What dvcl does |
|---|---|
| A file of the submit changed on the branch after your workspace's commit | Refused: get latest first (you choose which version each file keeps), then submit. Nobody's version is overwritten unseen. |
| Diversion has not finished uploading your changes | It waits, then submits. A submit never goes out with a partial upload. |
| Diversion does not answer while uploading (weak connection) | Asked again, up to 8 times and 3 minutes each, with sync left on so the upload goes on. Then nothing is submitted; what was uploaded stays uploaded for the next try. |
| Several changelists to submit | `dvcl submit <cl1> <cl2> -y`: online once, one commit each in the order given, the offline record once at the end. It stops at the first one that fails and says which went in. |
| A file saved while the submit runs | Kept as changed in the offline record (it was not in Diversion's list), so it stays in the list for the next submit. |
| Too many files for one command line | Several Diversion commits ("part i/n"). A last part with nothing left is fine. A part that fails leaves the rest in the changelist. |
| Big files | Before the submit: the size it adds to the history and the files over 50 MB. |
| The changelist was made on another branch | Refused: switch back, or move its files to a changelist of this branch. |
| The changelist holds folder entries (older dvcl) | Refused: `dvcl fix-folders <cl>` turns them into their files first (`--dry` shows what it does). |
| Files of the submit are locked | The preview (command line) says so, with who holds the lock, before you confirm. |
| After the submit | The offline record is taken again at the new commit. |

## Changelists

| Situation | What dvcl does |
|---|---|
| A new folder | Listed as its files (ignore rules applied). A changelist holds files only. |
| A deleted folder | Listed as its deleted files: a submit sends the ones chosen, not everything under the folder. |
| A new file you removed again | Gone from the list, not shown as deleted. |
| Adding through a folder or a wildcard | Only unassigned files are taken. Files of other changelists stay where they are and are counted (`--take` takes them too). A file named exactly, a #number or Unreal's list moves as asked. |
| A file of a changelist is no longer pending | Shown as not pending. `dvcl clean` removes such entries. |

## Shelves

| Situation | What dvcl does |
|---|---|
| Unshelving over files you changed | Window: it asks first. Command line: `dvcl unshelve` asks (or `-y`). Your versions of those files are copied to `.dvcl\get-backup` first. |
| A Diversion shelf, only some of its files wanted | The shelf's other files are put back as they were. |

## Offline (stay offline, the default)

| Situation | What dvcl does |
|---|---|
| An action needs Diversion (submit, get latest, shelve...) | Online for that action only, then offline again. |
| Sync was left on (a dvcl stopped mid-way, or turned on elsewhere) | The next dvcl pauses it, except during a download, or while another dvcl is working online. |
| The offline record was taken at another commit than the workspace's | The list warns (false changes possible). `dvcl record` (window: Tools > Refresh offline record) takes it again. |

## Branches

| Situation | What dvcl does |
|---|---|
| Switching with pending files | Refused, unless you take them along on purpose (`--take`). Refused while Unreal is open. |
| Merge conflicts | Resolved in Diversion (`dvcl merge-preview <branch>` opens its preview). |
| Merging a branch named `<parent>-...` | Into `<parent>` by default, when that branch exists (`--into` to choose). `--delete` deletes the branch once merged. |
| A new branch name breaks the workspace's rule | Warned and asked. The rule is `.dvcl\branch-rule.txt`: a regular expression, then what it means. No file, no rule. |
| Deleting a branch | Refused on the current branch, with a workspace on it, or with dvcl changelists made on it. Not merged: refused (`--force` on the command line), or asked again in the window. Window: right-click the branch in Branches. |

## Planned

- Open Diversion merges shown in the state bar.
- Locks: an optional lock when an Unreal asset is first changed.
- Back out a commit.
- Text files: a three-way merge instead of only yours or the branch's.
- A merged branch's commits in the commit graph; the branch in Unreal's title bar.
