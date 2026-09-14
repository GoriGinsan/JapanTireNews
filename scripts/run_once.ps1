$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot
$env:PYTHONIOENCODING = "utf-8"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$LogsDir = Join-Path $ProjectRoot "logs"
New-Item -ItemType Directory -Path $LogsDir -Force | Out-Null

function ConvertTo-ProcessArgument {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Argument
    )

    if ($Argument -notmatch '[\s"]') {
        return $Argument
    }

    return '"' + ($Argument -replace '"', '\"') + '"'
}

function Invoke-PythonNewsJob {
    param(
        [Parameter(Mandatory = $true)]
        [string]$PythonPath,

        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $PythonPath
    $startInfo.Arguments = ($Arguments | ForEach-Object { ConvertTo-ProcessArgument $_ }) -join " "
    $startInfo.WorkingDirectory = $ProjectRoot
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $startInfo.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $startInfo.EnvironmentVariables["PYTHONIOENCODING"] = "utf-8"
    $startInfo.EnvironmentVariables["PYTHONUTF8"] = "1"

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    [void]$process.Start()

    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()

    $lines = @()
    if (-not [string]::IsNullOrEmpty($stdout)) {
        $lines += $stdout -split "\r?\n"
    }
    if (-not [string]::IsNullOrEmpty($stderr)) {
        $lines += $stderr -split "\r?\n"
    }
    while ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq "") {
        if ($lines.Count -eq 1) {
            $lines = @()
        } else {
            $lines = @($lines[0..($lines.Count - 2)])
        }
    }

    return [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = @($lines)
    }
}

if (-not (Test-Path ".venv")) {
    python -m venv .venv
}

$StampPath = Join-Path $ProjectRoot ".venv\requirements.stamp"
$RequirementsPath = Join-Path $ProjectRoot "requirements.txt"
$NeedsInstall = -not (Test-Path $StampPath)

if (-not $NeedsInstall) {
    $NeedsInstall = (Get-Item $RequirementsPath).LastWriteTimeUtc -gt (Get-Item $StampPath).LastWriteTimeUtc
}

if ($NeedsInstall) {
    & ".\.venv\Scripts\python.exe" -m pip install -r requirements.txt
    New-Item -ItemType File -Path $StampPath -Force | Out-Null
}

$Stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz"
$RunLogPath = Join-Path $LogsDir ("run_{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
$Output = @()

try {
    $Result = Invoke-PythonNewsJob -PythonPath ".\.venv\Scripts\python.exe" -Arguments @("-m", "japan_tire_news")
    $Output = $Result.Output
    $ExitCode = $Result.ExitCode
    $Output | Set-Content -LiteralPath $RunLogPath -Encoding UTF8
    $Output | Write-Output

    if ($ExitCode -ne 0) {
        throw "japan_tire_news exited with code $ExitCode"
    }
} catch {
    $FailureText = @(
        "JapanTireNews scheduled run failed.",
        "",
        "Time: $Stamp",
        "Machine: $env:COMPUTERNAME",
        "Project: $ProjectRoot",
        "Log: $RunLogPath",
        "",
        "Error:",
        '```',
        "$($_.Exception.Message)",
        '```',
        "",
        "Output:",
        '```',
        ($Output -join "`r`n"),
        '```'
    ) -join "`r`n"

    $IssueTitle = "JapanTireNews scheduled run failed on $env:COMPUTERNAME"
    $HashInput = "$($_.Exception.Message)`n$($Output -join "`n")"
    $HashBytes = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($HashInput))
    $FailureHash = [Convert]::ToHexString($HashBytes)
    $LastFailureHashPath = Join-Path $LogsDir "last_failure_issue_hash.txt"
    $LastFailureHash = if (Test-Path $LastFailureHashPath) {
        Get-Content -LiteralPath $LastFailureHashPath -Raw
    } else {
        ""
    }

    if ($LastFailureHash.Trim() -ne $FailureHash) {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\create_github_issue.ps1" -Title $IssueTitle -Body $FailureText -Labels @("bug", "automation", "fatal")
        $FailureHash | Set-Content -LiteralPath $LastFailureHashPath -Encoding ASCII
    } else {
        Write-Warning "Skipping GitHub issue creation because this failure was already reported."
    }

    throw
}

