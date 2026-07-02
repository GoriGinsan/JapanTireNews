param(
    [string[]]$PythonArguments = @()
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot
. (Join-Path $PSScriptRoot "utf8.ps1")
$Utf8NoBom = Set-Utf8ProcessEncoding

function ConvertFrom-CommaSeparatedArguments {
    param([string[]]$Arguments)

    @($Arguments | ForEach-Object {
        $_ -split ","
    } | Where-Object {
        -not [string]::IsNullOrWhiteSpace($_)
    })
}

$PythonArguments = ConvertFrom-CommaSeparatedArguments -Arguments $PythonArguments

function ConvertTo-OutputLines {
    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return @()
    }

    $lines = $Text -split "\r?\n"
    if ($lines.Count -gt 0 -and $lines[-1] -eq "") {
        $lines = $lines[0..($lines.Count - 2)]
    }
    return @($lines)
}

function Invoke-Utf8Process {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FileName,

        [Parameter(Mandatory = $true)]
        [string]$Arguments
    )

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $FileName
    $startInfo.Arguments = $Arguments
    $startInfo.WorkingDirectory = $ProjectRoot
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = $Utf8NoBom
    $startInfo.StandardErrorEncoding = $Utf8NoBom
    $startInfo.EnvironmentVariables["PYTHONIOENCODING"] = "utf-8:replace"
    $startInfo.EnvironmentVariables["PYTHONUTF8"] = "1"

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo

    if (-not $process.Start()) {
        throw "Failed to start $FileName."
    }

    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $process.WaitForExit()

    $output = @()
    $output += ConvertTo-OutputLines -Text $stdoutTask.Result
    $output += ConvertTo-OutputLines -Text $stderrTask.Result

    [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = @($output)
    }
}

function Invoke-Utf8PythonNewsRun {
    param(
        [string[]]$Arguments = @()
    )

    Invoke-Utf8Process `
        -FileName (Join-Path $ProjectRoot ".venv\Scripts\python.exe") `
        -Arguments (Join-ProcessArguments -Arguments (@("-X", "utf8", "-m", "japan_tire_news") + $Arguments))
}

function Join-ProcessArguments {
    param([string[]]$Arguments)

    @($Arguments | ForEach-Object {
        if ($_ -match '[\s"]') {
            '"' + ($_.Replace('"', '\"')) + '"'
        } else {
            $_
        }
    }) -join " "
}

$LogsDir = Join-Path $ProjectRoot "logs"
New-Item -ItemType Directory -Path $LogsDir -Force | Out-Null

$StampPath = Join-Path $ProjectRoot ".venv\requirements.stamp"
$RequirementsPath = Join-Path $ProjectRoot "requirements.txt"
$Stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz"
$RunLogPath = Join-Path $LogsDir ("run_{0}.log" -f (Get-Date -Format "yyyyMMdd-HHmmss"))
$Output = @()

try {
    if (-not (Test-Path ".venv")) {
        $VenvResult = Invoke-Utf8Process -FileName "python" -Arguments "-X utf8 -m venv .venv"
        $Output += @($VenvResult.Output)
        if ($VenvResult.ExitCode -ne 0) {
            throw "python venv creation exited with code $($VenvResult.ExitCode)"
        }
    }

    $NeedsInstall = -not (Test-Path $StampPath)
    if (-not $NeedsInstall) {
        $NeedsInstall = (Get-Item $RequirementsPath).LastWriteTimeUtc -gt (Get-Item $StampPath).LastWriteTimeUtc
    }

    if ($NeedsInstall) {
        $PipResult = Invoke-Utf8Process `
            -FileName (Join-Path $ProjectRoot ".venv\Scripts\python.exe") `
            -Arguments "-X utf8 -m pip install -r requirements.txt"
        $Output += @($PipResult.Output)
        if ($PipResult.ExitCode -ne 0) {
            throw "pip install exited with code $($PipResult.ExitCode)"
        }
        New-Item -ItemType File -Path $StampPath -Force | Out-Null
    }

    $RunResult = Invoke-Utf8PythonNewsRun -Arguments $PythonArguments
    $Output += @($RunResult.Output)
    $ExitCode = $RunResult.ExitCode
    [System.IO.File]::WriteAllLines($RunLogPath, [string[]]$Output, $Utf8NoBom)
    Write-Output ("Wrote UTF-8 run log: {0}" -f $RunLogPath)
    Write-Output ("Captured output lines: {0}" -f $Output.Count)

    if ($ExitCode -ne 0) {
        throw "japan_tire_news exited with code $ExitCode"
    }
} catch {
    [System.IO.File]::WriteAllLines($RunLogPath, [string[]]$Output, $Utf8NoBom)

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
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try { $HashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($HashInput)) }
    finally { $sha256.Dispose() }
    $FailureHash = [System.BitConverter]::ToString($HashBytes).Replace("-", "").ToLower()
    $LastFailureHashPath = Join-Path $LogsDir "last_failure_issue_hash.txt"
    $LastFailureHash = if (Test-Path $LastFailureHashPath) {
        Get-Content -LiteralPath $LastFailureHashPath -Raw
    } else {
        ""
    }

    if ($LastFailureHash.Trim() -ne $FailureHash) {
        $FailureBodyFile = [System.IO.Path]::GetTempFileName()
        try {
            [System.IO.File]::WriteAllText($FailureBodyFile, $FailureText, $Utf8NoBom)
            $IssueResult = Invoke-Utf8Process `
                -FileName "powershell.exe" `
                -Arguments (Join-ProcessArguments -Arguments @(
                    "-NoProfile",
                    "-NonInteractive",
                    "-ExecutionPolicy",
                    "Bypass",
                    "-File",
                    ".\scripts\create_github_issue.ps1",
                    "-Title",
                    $IssueTitle,
                    "-BodyFile",
                    $FailureBodyFile,
                    "-Labels",
                    "bug,automation,fatal"
                ))
            $Output += @($IssueResult.Output)
            if ($IssueResult.ExitCode -ne 0) {
                [System.IO.File]::WriteAllLines($RunLogPath, [string[]]$Output, $Utf8NoBom)
                throw "GitHub issue creation exited with code $($IssueResult.ExitCode)"
            }
        } finally {
            Remove-Item -LiteralPath $FailureBodyFile -Force -ErrorAction SilentlyContinue
        }
        $FailureHash | Set-Content -LiteralPath $LastFailureHashPath -Encoding ASCII
    } else {
        Write-Warning "Skipping GitHub issue creation because this failure was already reported."
    }

    throw
}

