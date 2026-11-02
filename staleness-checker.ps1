<#
.SYNOPSIS
    Checks _summary.md files in monitored folders against their containing folder's contents
    and reports folders where enough sibling entries have been modified after the summary's
    "Last revised:" date to warrant attention.
 
.DESCRIPTION
    For each folder in $Folders, the script:
      1. Reads "_summary.md" and parses the "Last revised: YYYY-MM-DD" line.
      2. Lists top-level entries (files and subdirectories), excluding the summary itself,
         hidden entries, and other underscore-prefixed metadata files.
      3. Counts entries with a modification date later than the summary's last-revised date.
      4. Flags folders where the count meets or exceeds $Threshold.
 
    Output is written as a Markdown report in the vault, where it surfaces naturally in
    the Obsidian workflow. The report is overwritten on each run.
 
.PARAMETER VaultRoot
    Path to the Obsidian vault root.
 
.PARAMETER Folders
    Folder paths (relative to VaultRoot) containing _summary.md files to check.
 
.PARAMETER Threshold
    Minimum number of stale entries required to flag a folder. Default: 2.
 
.PARAMETER ReportPath
    Path (relative to VaultRoot) where the report is written. The leading underscore
    prevents the report itself from being counted by future staleness checks.
 
.EXAMPLE
    .\staleness-checker.ps1
    Runs with all defaults.
 
.EXAMPLE
    .\staleness-checker.ps1 -Threshold 1
    Lower the trigger to a single stale entry (useful for testing).
#>
 
[CmdletBinding()]
param(
    [string]$VaultRoot = "$HOME\OneDrive\Documents\Obsidian Vault",
 
    [string[]]$Folders = @(
        "IAI\EC-POC\ec-threads",
        "IAI\AITS\aits-threads",
        "IAI\TP\tp-threads",
        "IAI\EC-POC\PA-observations",
        # "IAI\EC-POC\ec-behavior",   # uncomment to monitor the Sam behavior log
        "events-2026"
    ),
 
    [int]$Threshold = 2,
 
    [string]$ReportPath = "IAI\_status\_staleness.md"
)
 
$ErrorActionPreference = "Stop"
 
$today = Get-Date -Format "yyyy-MM-dd"
$report = New-Object System.Collections.Generic.List[string]
 
$report.Add("# Summary Staleness Report")
$report.Add("")
$report.Add("Generated: $today")
$report.Add("")
$report.Add("Threshold: $Threshold modified entries.")
$report.Add("")
$report.Add("---")
$report.Add("")
 
$flagged = @()
$skipped = @()
 
foreach ($rel in $Folders) {
    $folderPath = Join-Path $VaultRoot $rel
 
    if (-not (Test-Path -LiteralPath $folderPath)) {
        $skipped += "**$rel**: folder not found"
        continue
    }
 
    $summaryPath = Join-Path $folderPath "_summary.md"
    if (-not (Test-Path -LiteralPath $summaryPath)) {
        $skipped += "**$rel**: no _summary.md"
        continue
    }
 
    $summaryContent = Get-Content -LiteralPath $summaryPath -Raw
    $match = [regex]::Match($summaryContent, '(?m)^Last revised:\s*(\d{4}-\d{2}-\d{2})')
    if (-not $match.Success) {
        $skipped += "**$rel**: could not parse 'Last revised:' from _summary.md"
        continue
    }
    $lastRevised = $match.Groups[1].Value
 
    # Top-level siblings, excluding the summary itself, hidden entries (.foo),
    # and other underscore-prefixed metadata files (_foo)
    $siblings = Get-ChildItem -LiteralPath $folderPath | Where-Object {
        $_.Name -notmatch '^[._]'
    }
 
    $stale = $siblings |
        Where-Object { $_.LastWriteTime.ToString("yyyy-MM-dd") -gt $lastRevised } |
        Sort-Object LastWriteTime
 
    $staleCount = @($stale).Count
 
    if ($staleCount -ge $Threshold) {
        $flagged += [pscustomobject]@{
            Folder       = $rel
            LastRevised  = $lastRevised
            StaleCount   = $staleCount
            StaleEntries = $stale
        }
    }
}
 
if ($flagged.Count -eq 0) {
    $report.Add("All monitored summaries are within threshold. No action needed.")
    $report.Add("")
} else {
    $report.Add("## Folders flagged for review")
    $report.Add("")
    foreach ($item in $flagged) {
        $report.Add("### $($item.Folder)")
        $report.Add("")
        $report.Add("- Summary's last-revised date: $($item.LastRevised)")
        $report.Add("- Modified-since count: $($item.StaleCount)")
        $report.Add("- Modified entries:")
        foreach ($entry in $item.StaleEntries) {
            $entryDate = $entry.LastWriteTime.ToString("yyyy-MM-dd")
            $kind = if ($entry.PSIsContainer) { "dir" } else { "file" }
            $report.Add("    - $($entry.Name) ($kind, $entryDate)")
        }
        $report.Add("")
    }
}
 
if ($skipped.Count -gt 0) {
    $report.Add("## Skipped")
    $report.Add("")
    foreach ($s in $skipped) {
        $report.Add("- $s")
    }
    $report.Add("")
}
 
$report.Add("---")
$report.Add("")
$report.Add("Monitored folders:")
foreach ($f in $Folders) {
    $report.Add("- ``$f``")
}
 
$reportFullPath = Join-Path $VaultRoot $ReportPath
$reportDir = Split-Path $reportFullPath -Parent
if (-not (Test-Path -LiteralPath $reportDir)) {
    New-Item -ItemType Directory -Path $reportDir | Out-Null
}
 
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllLines($reportFullPath, $report, $utf8NoBom)
 
Write-Host "Report written to: $reportFullPath"
Write-Host "Folders flagged: $($flagged.Count)"
if ($skipped.Count -gt 0) {
    Write-Host "Folders skipped: $($skipped.Count)"
}
