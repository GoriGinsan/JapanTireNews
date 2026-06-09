param(
    [int]$Limit = 20,
    [string]$StatePath = ""
)

$ErrorActionPreference = "Stop"

function Initialize-ToolPath {
    $paths = @(
        "C:\Program Files\Git\cmd",
        "C:\Program Files\GitHub CLI",
        "C:\Program Files\nodejs",
        "$env:APPDATA\npm"
    )

    [array]::Reverse($paths)
    foreach ($path in $paths) {
        if ((Test-Path $path) -and ($env:PATH -notlike "*$path*")) {
            $env:PATH = "$path;$env:PATH"
        }
    }
}

function Resolve-GhCommand {
    $command = Get-Command gh -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    $candidates = @(
        "C:\Program Files\GitHub CLI\gh.exe",
        "$env:LOCALAPPDATA\Programs\GitHub CLI\gh.exe"
    )

    foreach ($candidate in $candidates) {
        if (Test-Path $candidate) {
            return $candidate
        }
    }

    throw "GitHub CLI was not found. Install gh and run gh auth login."
}

function ConvertTo-Hashtable {
    param($Object)

    $table = @{}
    if (-not $Object) {
        return $table
    }

    $Object.PSObject.Properties | ForEach-Object {
        $table[$_.Name] = $_.Value
    }
    return $table
}

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot
Initialize-ToolPath

$Utf8NoBom = New-Object System.Text.UTF8Encoding -ArgumentList $false
$env:PYTHONIOENCODING = "utf-8:replace"
$env:PYTHONUTF8 = "1"
[Console]::InputEncoding = $Utf8NoBom
[Console]::OutputEncoding = $Utf8NoBom
$OutputEncoding = $Utf8NoBom

$logsDir = Join-Path $ProjectRoot "logs"
New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
if ([string]::IsNullOrWhiteSpace($StatePath)) {
    $StatePath = Join-Path $logsDir "codex_issue_watch_state.json"
}

$gh = Resolve-GhCommand
$issuesJson = & $gh issue list --state open --limit $Limit --json number,title,updatedAt,labels,url
if ($LASTEXITCODE -ne 0) {
    throw "gh issue list failed."
}

$issuesJsonText = ($issuesJson -join "`n").Trim()
if ([string]::IsNullOrWhiteSpace($issuesJsonText) -or $issuesJsonText -eq "[]") {
    Write-Host "No open GitHub issues."
    return
}

$parsedIssues = $issuesJsonText | ConvertFrom-Json
$issues = @()
if ($null -ne $parsedIssues) {
    $issues = @($parsedIssues)
}
if ($issues.Count -eq 0) {
    Write-Host "No open GitHub issues."
    return
}

$state = @{}
if (Test-Path $StatePath) {
    $state = ConvertTo-Hashtable (Get-Content -LiteralPath $StatePath -Raw | ConvertFrom-Json)
}

$newOrUpdatedIssues = @(
    $issues | Where-Object {
        if ($null -eq $_ -or $null -eq $_.number -or [string]::IsNullOrWhiteSpace([string]$_.updatedAt)) {
            return $false
        }
        $key = [string]$_.number
        return (-not $state.ContainsKey($key) -or $state[$key] -ne $_.updatedAt)
    }
)

if ($newOrUpdatedIssues.Count -eq 0) {
    Write-Host "No new or updated GitHub issues."
    return
}

$summaryPath = Join-Path $logsDir ("codex_issue_watch_trigger_{0}.md" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
$summaryLines = @(
    "# Codex issue watcher trigger",
    "",
    "Time: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')",
    "",
    "Issues:"
)
foreach ($issue in $newOrUpdatedIssues) {
    $labelText = ($issue.labels | ForEach-Object { $_.name }) -join ", "
    $summaryLines += "- #$($issue.number) $($issue.title) [$labelText] $($issue.url)"
}
$summaryLines -join "`r`n" | Set-Content -LiteralPath $summaryPath -Encoding UTF8

Write-Host "New or updated issues detected. Starting Codex autofix review."
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\daily_codex_review.ps1" -Autofix
if ($LASTEXITCODE -ne 0) {
    throw "Codex autofix review failed with exit code $LASTEXITCODE."
}

foreach ($issue in $newOrUpdatedIssues) {
    $state[[string]$issue.number] = $issue.updatedAt
}
$state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $StatePath -Encoding UTF8
Write-Host "Issue watcher state updated: $StatePath"
