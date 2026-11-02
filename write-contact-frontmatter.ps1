<#
.SYNOPSIS
    Write YAML frontmatter into Obsidian contact files, from a wide tag matrix.

.DESCRIPTION
    Reads the con_tags worksheet export directly: a first column of filenames
    followed by one column per tag holding TRUE where the tag applies. No
    reshaping by hand is needed.

    Optionally reads a second, long-form TSV of overrides carrying
    filename / affiliation / email / correspondence, for the cases where a
    contact file does not state those fields or states them wrongly.

    Field resolution, in order:
      1. A non-empty value in the overrides file wins.
      2. A single hyphen "-" in the overrides file forces the field empty.
      3. Otherwise the contact file's own bullet block is parsed, e.g.
         - **Affiliation**: Brown University
      4. Failing that, a bare label line is parsed, e.g.
         Email: klgold@bu.edu
      5. Failing that, the field is written empty and reported.

    Filenames may be given with or without the .md extension.

.PARAMETER Force
    Regenerate frontmatter on files that already have it. Without this,
    such files are skipped.

.PARAMETER DryRun
    Report what would happen without writing anything. Run this first.

.EXAMPLE
    .\write-contact-frontmatter.ps1 -DryRun
    .\write-contact-frontmatter.ps1 -Force -DryRun
    .\write-contact-frontmatter.ps1 -Force

.NOTES
    Writes UTF-8 without BOM and LF line endings, matching vault convention.
    The vault is git-backed, so a bad run is recoverable with git checkout.
#>

[CmdletBinding()]
param(
    [string] $TagsPath      = "C:\Users\tthra\OneDrive\Documents\Obsidian Vault\IAI\_status\interested-parties\con_tags-2026-08-26-1910.txt",
    [string] $OverridesPath = "C:\Users\tthra\OneDrive\Documents\Obsidian Vault\tt_admin\_Claude-drafts\contact-overrides.tsv",
    [string] $ContactsDir   = "C:\Users\tthra\OneDrive\Documents\Obsidian Vault\contacts\markdown-2026",
    [switch] $Force,
    [switch] $DryRun
)

$ErrorActionPreference = 'Stop'
$today = Get-Date -Format 'yyyy-MM-dd'

if (-not (Test-Path -LiteralPath $TagsPath))    { throw "Tags file not found: $TagsPath" }
if (-not (Test-Path -LiteralPath $ContactsDir)) { throw "Contacts folder not found: $ContactsDir" }

function Clean-Value {
    param([string] $Value)
    if ($null -eq $Value) { return $null }
    $v = $Value.Trim().Trim('`').Trim()
    if ($v -in @('', 'n/a', 'N/A', 'TBD', 'tbd')) { return $null }
    return $v
}

function Get-BulletField {
    param([string] $Text, [string] $Label)
    $pattern = '(?m)^\s*[-*]\s*\*\*' + [regex]::Escape($Label) + '\*\*\s*:\s*(.+?)\s*$'
    $m = [regex]::Match($Text, $pattern)
    if (-not $m.Success) { return $null }
    return Clean-Value $m.Groups[1].Value
}

function Get-PlainField {
    param([string] $Text, [string] $Label)
    $pattern = '(?m)^\s*' + [regex]::Escape($Label) + '\s*:\s*(.+?)\s*$'
    $m = [regex]::Match($Text, $pattern)
    if (-not $m.Success) { return $null }
    return Clean-Value $m.Groups[1].Value
}

function Resolve-Field {
    param([string] $OverrideValue, [string] $Text, [string] $BulletLabel, [string] $PlainLabel)
    $t = if ($null -eq $OverrideValue) { '' } else { $OverrideValue.Trim() }
    if ($t -eq '-')                            { return $null }
    if (-not [string]::IsNullOrWhiteSpace($t)) { return $t }
    $v = Get-BulletField -Text $Text -Label $BulletLabel
    if ($v) { return $v }
    if ($PlainLabel) {
        $v = Get-PlainField -Text $Text -Label $PlainLabel
        if ($v) { return $v }
    }
    return $null
}

function ConvertTo-YamlScalar {
    param([string] $Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return '""' }
    return '"' + ($Value -replace '"', '\"') + '"'
}

function Normalize-Key {
    param([string] $Name)
    $n = $Name.Trim()
    if ($n.EndsWith('.md')) { $n = $n.Substring(0, $n.Length - 3) }
    return $n
}

# ---- load overrides, keyed by normalized filename ----------------------------

$overrides = @{}
if (Test-Path -LiteralPath $OverridesPath) {
    foreach ($o in (Import-Csv -LiteralPath $OverridesPath -Delimiter "`t" -Encoding UTF8)) {
        if ([string]::IsNullOrWhiteSpace($o.filename)) { continue }
        $overrides[(Normalize-Key $o.filename)] = $o
    }
    Write-Host ("overrides loaded: {0}" -f $overrides.Count)
}
else {
    Write-Host "no overrides file found; using file contents only" -ForegroundColor Yellow
}

# ---- load the wide tag matrix ------------------------------------------------

$tagRows = Import-Csv -LiteralPath $TagsPath -Delimiter "`t" -Encoding UTF8
if ($tagRows.Count -eq 0) { throw "Tags file has no rows." }

$allColumns  = $tagRows[0].PSObject.Properties.Name
$nameColumn  = $allColumns[0]
$reserved    = @($nameColumn, 'type', 'affiliation', 'email', 'correspondence')
$tagColumns  = $allColumns | Where-Object { $_ -notin $reserved -and -not [string]::IsNullOrWhiteSpace($_) }

Write-Host ("tag columns: {0}" -f ($tagColumns -join ', '))
Write-Host ""

$written = New-Object System.Collections.Generic.List[string]
$rebuilt = New-Object System.Collections.Generic.List[string]
$skipped = New-Object System.Collections.Generic.List[string]
$missing = New-Object System.Collections.Generic.List[string]
$gaps    = New-Object System.Collections.Generic.List[string]

foreach ($row in $tagRows) {

    $raw = $row.$nameColumn
    if ([string]::IsNullOrWhiteSpace($raw)) { continue }

    $key  = Normalize-Key $raw
    $name = $key + '.md'
    $path = Join-Path $ContactsDir $name

    if (-not (Test-Path -LiteralPath $path)) { $missing.Add($name); continue }

    $content  = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
    $body     = $content -replace "`r`n", "`n"
    $hadFront = $body -match '^\uFEFF?---\n'

    if ($hadFront) {
        if (-not $Force) { $skipped.Add($name); continue }
        # strip the leading frontmatter block, up to and including its closing ---
        $body = [regex]::Replace($body, '^\uFEFF?---\n.*?\n---\n', '', 'Singleline')
    }

    $ov = $overrides[$key]

    $affiliation    = Resolve-Field $(if ($ov) { $ov.affiliation }    else { '' }) $body 'Affiliation'    $null
    $email          = Resolve-Field $(if ($ov) { $ov.email }          else { '' }) $body 'Email'          'Email'
    $correspondence = Resolve-Field $(if ($ov) { $ov.correspondence } else { '' }) $body 'Correspondence' 'Correspondence log'

    $absent = @()
    if (-not $affiliation)    { $absent += 'affiliation' }
    if (-not $email)          { $absent += 'email' }
    if (-not $correspondence) { $absent += 'correspondence' }
    if ($absent.Count -gt 0)  { $gaps.Add("$name : " + ($absent -join ', ')) }

    $tagList = @()
    foreach ($col in $tagColumns) {
        $val = $row.$col
        if ($null -ne $val -and $val.ToString().Trim().ToUpper() -eq 'TRUE') { $tagList += $col }
    }
    $tagYaml = '[' + ($tagList -join ', ') + ']'

    $type = 'person'
    if ($ov -and -not [string]::IsNullOrWhiteSpace($ov.type)) { $type = $ov.type.Trim() }

    $frontmatter = @(
        '---'
        "type: $type"
        "affiliation: $(ConvertTo-YamlScalar $affiliation)"
        "email: $(ConvertTo-YamlScalar $email)"
        "correspondence: $(ConvertTo-YamlScalar $correspondence)"
        "tags: $tagYaml"
        "updated: $today"
        '---'
        ''
    ) -join "`n"

    if ($DryRun) {
        $label = if ($hadFront) { 'would rebuild' } else { 'would write' }
        Write-Host "--- $label $name ---" -ForegroundColor Cyan
        Write-Host $frontmatter
    }
    else {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($path, $frontmatter + $body, $utf8NoBom)
    }

    if ($hadFront) { $rebuilt.Add($name) } else { $written.Add($name) }
}

Write-Host ""
Write-Host "==== summary ====" -ForegroundColor Green
Write-Host ("new frontmatter: {0}" -f $written.Count)
Write-Host ("rebuilt existing: {0}" -f $rebuilt.Count)
Write-Host ("skipped, already had frontmatter: {0}" -f $skipped.Count)
Write-Host ("file not found: {0}" -f $missing.Count)
foreach ($m in $missing) { Write-Host "    $m" -ForegroundColor Yellow }
Write-Host ("fields left empty: {0}" -f $gaps.Count)
foreach ($g in $gaps) { Write-Host "    $g" -ForegroundColor Yellow }
