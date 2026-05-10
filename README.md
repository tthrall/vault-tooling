# vault-tooling

Personal infrastructure scripts for the Obsidian vault that hosts the EDA Companion project, related notes, and event records. Currently a single PowerShell script with room for additional utilities as needs arise.

## Prerequisites

Windows with PowerShell 5.1 or later (the default on Windows 10 and 11). The scripts assume the standard OneDrive path for the vault.

## Scripts

### staleness-checker.ps1

Inspects `_summary.md` files in monitored folders and flags folders where enough sibling entries have been modified after the summary's "Last revised:" date to warrant attention. Writes a Markdown report to a known location in the vault.

**Default monitored folders:**

- `EDA-LLM/threads/`
- `events-2026/`
- `EDA-LLM/Positron-notes/`

**Default threshold:** 2 modified entries.

**Report location:** `EDA-LLM/_status/_staleness.md`. The leading underscore prevents the report itself from being counted by future staleness checks.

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

## Maintenance notes

When a new `_summary.md` convention is adopted in another vault folder, add the folder to the `$Folders` default list and commit with a brief message such as `staleness-checker: add SAL-notes to monitored folders`.

When the vault root path changes (for example, a OneDrive reorganization), update the `$VaultRoot` default in the script.
