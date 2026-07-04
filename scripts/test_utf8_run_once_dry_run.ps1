$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot
. (Join-Path $PSScriptRoot "utf8.ps1")
$Utf8NoBom = Set-Utf8ProcessEncoding

$startInfo = New-Object System.Diagnostics.ProcessStartInfo
$startInfo.FileName = "powershell.exe"
$startInfo.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File .\scripts\run_once.ps1 -PythonArguments --dry-run,--force"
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
    throw "Failed to start run_once UTF-8 dry-run regression process."
}

$stdoutTask = $process.StandardOutput.ReadToEndAsync()
$stderrTask = $process.StandardError.ReadToEndAsync()
$process.WaitForExit()

$stdout = $stdoutTask.Result.Trim()
$stderr = $stderrTask.Result.Trim()

if ($process.ExitCode -ne 0) {
    throw "run_once UTF-8 dry-run regression exited with code $($process.ExitCode): $stderr"
}

if ($stdout -notmatch "Wrote UTF-8 run log:" -or $stdout -notmatch "Captured output lines:") {
    throw "run_once UTF-8 dry-run regression did not report expected UTF-8 log capture. Output: $stdout"
}

Write-Output "run_once UTF-8 dry-run regression passed."
