# vault-tooling

Personal infrastructure for the Obsidian vault that hosts the Instructional AI (IAI) program, related professional notes, and event records. Two pieces of machinery are documented here. One lives in this repo (`staleness-checker.ps1`). The other does not: the vault's automatic backup runs from an Obsidian plugin whose settings live inside the vault's own `.obsidian/` folder, which the backup excludes, so those settings are recorded here or nowhere.

## Prerequisites

Windows with PowerShell 5.1 or later (the default on Windows 10 and 11). The scripts assume the standard OneDrive path for the vault: `C:\Users\tthra\OneDrive\Documents\Obsidian Vault`.

---

## Vault backup

### What it is

The vault is itself a git repository, pushed to the private GitHub repo `obsidian-vault-backup`. It is the primary safety net for file-level recovery. Established 2026-03-28; the setup session is recorded in `Claude-sessions/2026-03-28.md` inside the vault.

Two implementation details from that setup are easy to forget and hard to rediscover. The vault's `.git` directory is hidden from OneDrive sync via `attrib +S`, so OneDrive and git do not fight over it. And `.gitignore` uses an ignore-everything-then-whitelist pattern rather than an exclusion list, which means **a new top-level folder is invisible to the backup until it is explicitly whitelisted**.

### What drives the commits

The [Obsidian Git](https://github.com/Vinzent03/obsidian-git) community plugin, configured inside Obsidian, not by any script in this repo. Its settings file is `.obsidian/plugins/obsidian-git/data.json` within the vault. That path is excluded from the backup by the `.obsidian/` rule, so the plugin's configuration is not itself backed up.

Settings as of 2026-07-27:

| Setting | Value | Effect |
| --- | --- | --- |
| `autoSaveInterval` | `120` | Commits every 120 minutes, but only while Obsidian is running |
| `autoPushInterval` | `0` | **Unused.** Only takes effect when `differentIntervalCommitAndPush` is `true` |
| `differentIntervalCommitAndPush` | `false` | Commit and push share one timer, so the backup action does both |
| `autoCommitOnlyStaged` | `false` | Commits every change, not only what was staged |
| `pullBeforePush` | `true` | Pulls before pushing |
| `autoBackupAfterFileChange` | `false` | Commits on the timer, not on save |
| `commitMessage` | `vault backup: {{date}}` | Why the history is full of `vault backup: YYYY-MM-DD HH:mm:ss` entries |

So the plugin **commits and pushes on the same 120-minute timer**, unattended, whenever Obsidian is running. There is no manual gate between placing a file in a whitelisted folder and its arrival on GitHub.

Verified 2026-07-27: a `.gitignore` change placed by hand around 12:05 was already committed and pushed as `vault backup: 2026-07-27 12:27:02` before any git command was typed. An earlier reading of `autoPushInterval: 0` as "automatic push is off" was wrong, and is recorded here so the mistake is not made twice.

Manual backup on demand: `Ctrl+P`, then "Git: Create backup".

Note for the record: auto-backup was **disabled** (`autoSaveInterval = 0`) when the repo was set up in March, and was enabled at some later, unrecorded date.

### Consequences worth knowing

**A machine commit can absorb hand-staged work, and publish it.** Because the plugin commits and pushes everything on a two-hour timer, a deliberate change staged with `git add` can be swept into a commit labeled `vault backup: ...` and sent to the remote before it gets its own message. When a change deserves a legible entry in the history, such as a `.gitignore` rule change, commit it promptly with its own message rather than leaving it staged.

**The decision point is placement, not push.** Anything moved into a whitelisted vault folder reaches GitHub within two hours without further action. Whether a file belongs in the remote is therefore settled before it is placed, not at a commit prompt.

**Moving a folder across the whitelist boundary silently drops it.** If tracked files move to a location outside the whitelist, the next automatic commit records the deletions, and the files are then in the history but not in the current tree. Whitelist the destination first, or accept a gap that lasts until the next commit. This happened on 2026-07-27 and resolved harmlessly, but only because the move was noticed the same morning.

**Binaries are not backed up.** The exclusion rules drop `.docx`, `.xlsx`, `.pptx`, `.pdf`, `.zip`, and images. Any single-copy authored binary lives only on local disk and in OneDrive.

### What is covered

Whitelisted top-level folders, as of 2026-07-27:

- `IAI/`
- `professional-interests/` (which contains `ADSA/`, `Stanford-GSE/`, `JBG-ALICE-etc/`, `tt_prof_dev/`, `tt_career_options/`, and others)
- `Claude-sessions/`
- `contacts/`
- `correspondence/`
- `events-2026/`

Plus `.gitignore` and `.gitattributes` themselves.

Not covered, by omission from the whitelist rather than by an exclusion rule: `Obsidian-tt-notes/`, `personal-interests/`, `Positron-release-notes/`, and `tt_admin/` (which holds the Claude draft staging folder and is deliberately out).

Excluded regardless of location: `.obsidian/`, any `z-warehouse/` directory at any depth (superseded versions are a local-disk net against a bad edit; the repo's job is recovery of current state), Quarto output directories (`*_files/`), rendered HTML, the binary types listed above, and OS artifacts.

### Line endings

A `.gitattributes` at the vault root, added 2026-07-25, normalizes text to LF on the way into the repository (`* text=auto eol=lf`, with per-type rules and explicit binary marks). Files authored by Windows tools may therefore be CRLF on disk and LF in the repo, and git will report "CRLF will be replaced by LF" on add. That warning is informational. The practical effect is that working-tree line endings no longer produce diffs, so line endings need no ongoing attention from anyone.

### If pushes fail

**Symptom.** An error notice flashes and vanishes at each automatic backup, too briefly to copy, while local commits continue normally. Because commits succeed, nothing looks wrong in the vault; only GitHub falls behind.

**How to check without the notice.** Compare the two logs inside the vault's `.git` folder: `.git\logs\HEAD` records every local commit, and `.git\logs\refs\remotes\origin\main` records every successful push. If the second stops while the first carries on, pushes are failing. Then run `git status`, which reports how far the local branch is ahead of `origin/main`, and `git fsck`, which names any damaged file.

**What happened on 2026-11-01.** Pushes had silently failed since 2026-10-14. The file `.git\refs\remotes\origin\main`, which records where GitHub's copy stands, held 41 null bytes instead of a commit ID, and its push log ended in null bytes; probably a write cut short (a crash, sleep, or OneDrive), though the cause was not confirmed. With `pullBeforePush` set, the plugin's pull failed on the bad file every two hours. `git fsck` reported only that file and its log; every object was intact.

**The fix**, with Obsidian closed so the plugin cannot run midway:

```powershell
cd "C:\Users\tthra\OneDrive\Documents\Obsidian Vault"
git fsck                                   # stop if it reports more than the bad ref
New-Item -ItemType Directory .git\corrupt-YYYY-MM-DD
Move-Item .git\refs\remotes\origin\main .git\corrupt-YYYY-MM-DD\ref-origin-main
Move-Item .git\logs\refs\remotes\origin\main .git\corrupt-YYYY-MM-DD\log-origin-main
git fetch origin                           # recreates origin/main from GitHub
git status                                 # expect "ahead of 'origin/main' by N commits"
git push origin main
```

Move the bad files out of `.git\refs` entirely. Renaming them in place (for example to `main.corrupt`) leaves them where git looks for references, and `git fetch` then fails on the renamed file as a bad ref of its own. On 2026-11-01 the push sent 56 commits, from `7a710f0` to `ee06bc4`.

### Restoring

```powershell
git clone https://github.com/tthrall/obsidian-vault-backup.git
```

The clone gives back the whitelisted markdown and plain-text content. It does not give back Obsidian's configuration, plugins, the Obsidian Git settings above, warehoused versions, or any binary. Those need separate recovery from OneDrive or reconstruction.

---

## Scripts

### staleness-checker.ps1

Inspects `_summary.md` files in monitored folders and flags folders where enough sibling entries have been modified after the summary's "Last revised:" date to warrant attention. Writes a Markdown report to a known location in the vault.

**Default monitored folders** (these are the script's current defaults; earlier versions of this README documented the pre-2026-05-29 `EDA-LLM/` paths, which no longer exist):

- `IAI\EC-POC\ec-threads`
- `IAI\AITS\aits-threads`
- `IAI\TP\tp-threads`
- `IAI\EC-POC\PA-observations`
- `events-2026`

`IAI\EC-POC\ec-behavior` is present in the script but commented out.

**Default threshold:** 2 modified entries.

**Report location:** `IAI\_status\_staleness.md`. The leading underscore prevents the report itself from being counted by future staleness checks.

#### Manual run

```powershell
& "C:\Users\tthra\OneDrive\Documents\GitHub\vault-tooling\staleness-checker.ps1"
```

If the default execution policy is restrictive:

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\tthra\OneDrive\Documents\GitHub\vault-tooling\staleness-checker.ps1"
```

To verify the staleness logic by triggering on any modification:

```powershell
& "C:\Users\tthra\OneDrive\Documents\GitHub\vault-tooling\staleness-checker.ps1" -Threshold 1
```

#### Scheduled weekly run

Unlike the vault backup, this one does use Task Scheduler. To confirm whether the task exists on the current machine:

```powershell
Get-ScheduledTask | Where-Object { $_.TaskName -like '*Staleness*' }
```

To create it:

1. Open Task Scheduler (`Win+R`, type `taskschd.msc`).
2. In the right pane, click **Create Basic Task**.
3. Name: `Summary Staleness Check`. Description: `Weekly check of _summary.md files in the Obsidian vault.`
4. Trigger: Weekly. Pick a day and time the laptop is reliably on (Monday 9:00 AM is a common choice).
5. Action: Start a program.
6. Program/script: `powershell.exe`
7. Add arguments: `-NoProfile -ExecutionPolicy Bypass -File "C:\Users\tthra\OneDrive\Documents\GitHub\vault-tooling\staleness-checker.ps1"`
8. Leave **Start in** blank. Click Next, review, Finish.

To verify without waiting a week: find the task in the Task Scheduler Library, right-click, choose **Run**. It executes immediately and updates the report.

To allow the task to run on battery: find the task in the Library, double-click, go to the **Conditions** tab, uncheck **Start the task only if the computer is on AC power**.

#### Customization

To add a new monitored folder permanently, edit the `$Folders` parameter default list at the top of the script. To monitor only some folders for a specific run, pass a `-Folders` argument. To change the threshold, pass `-Threshold N`.

---

## Maintenance notes

When a new `_summary.md` convention is adopted in another vault folder, add the folder to the `$Folders` default list and commit with a brief message such as `staleness-checker: add SAL-notes to monitored folders`.

When the vault root path changes (for example, a OneDrive reorganization), update the `$VaultRoot` default in the script.

**When the vault is reorganized**, three things need to move together and have historically not: the script's `$Folders` list, this README, and the vault's `.gitignore` whitelist. Two instances so far, both the same shape. The 2026-05-29 rename from `EDA-LLM/` to `IAI/` reached the script the next day, reached this README on 2026-07-27, and never reached the whitelist at all, which left the entire program tree outside the backup for two months. Separately, `tt_prof_dev/` moved from the vault root into `professional-interests/` at an unrecorded date, leaving `!/tt_prof_dev/` in the whitelist pointing at nothing and its contents unbacked until `professional-interests/` was whitelisted on 2026-07-27. Treat the three as one change, and after any move, confirm coverage with `git status --short --untracked-files=all` rather than assuming.

**When the Obsidian Git settings change**, update the settings table above. Those settings are not backed up, so this file is their only record.

**Stale defaults in `write-contact-frontmatter.ps1`**, noted 2026-11-01 and harmless until the script is next run by hand: `$TagsPath` names `IAI\_status\interested-parties\con_tags-2026-08-26-1910.txt`, but that folder now holds `dd_tags-2026-08-26-1910.txt`; and `$OverridesPath` points to `tt_admin\_Claude-drafts\contact-overrides.tsv`, but the file now lives in this repo. Correct both, or pass `-TagsPath` and `-OverridesPath`, before the next run.
