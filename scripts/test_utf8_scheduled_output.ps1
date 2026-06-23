$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot
. (Join-Path $PSScriptRoot "utf8.ps1")
$Utf8NoBom = Set-Utf8ProcessEncoding

$ExpectedBytes = [Convert]::FromBase64String("dG9waWM6dG95by1tNjM1")
$Expected = $Utf8NoBom.GetString($ExpectedBytes)
$TitleBytes = [Convert]::FromBase64String("44OI44O844Oo44O8IOWwj+Wei+ODiOODqeODg+OCryDjgqrjg7zjg6vjgqbjgqfjgrbjg7wgTTYzNe+8iOeZuuihqO+8iQ==")
$Title = $Utf8NoBom.GetString($TitleBytes)

$startInfo = New-Object System.Diagnostics.ProcessStartInfo
$startInfo.FileName = Join-Path $ProjectRoot ".venv\Scripts\python.exe"
$startInfo.Arguments = "-X utf8 -c `"from japan_tire_news.runner import _title_key; print(_title_key('$Title'))`""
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
    throw "Failed to start UTF-8 output regression process."
}

$stdoutTask = $process.StandardOutput.ReadToEndAsync()
$stderrTask = $process.StandardError.ReadToEndAsync()
$process.WaitForExit()

$stdout = $stdoutTask.Result.Trim()
$stderr = $stderrTask.Result.Trim()

if ($process.ExitCode -ne 0) {
    throw "UTF-8 output regression process exited with code $($process.ExitCode): $stderr"
}

if ($stdout -ne $Expected) {
    throw "UTF-8 output was corrupted. Expected '$Expected' but got '$stdout'."
}

Write-Output "UTF-8 scheduled output regression passed."
