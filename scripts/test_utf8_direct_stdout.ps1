$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot
. (Join-Path $PSScriptRoot "utf8.ps1")
$Utf8NoBom = Set-Utf8ProcessEncoding

$TextBytes = [Convert]::FromBase64String("7ZWc6rWt7YOA7J2065SUUiBNNjM1")
$Expected = $Utf8NoBom.GetString($TextBytes)
$Cp932Strict = [System.Text.Encoding]::GetEncoding(
    932,
    [System.Text.EncoderExceptionFallback]::new(),
    [System.Text.DecoderExceptionFallback]::new()
)

try {
    $null = $Cp932Strict.GetBytes($Expected)
    throw "Regression text must contain characters that cannot be encoded as cp932."
} catch [System.Text.EncoderFallbackException] {
    # Expected: this text reproduces the Windows console failure mode.
}

$startInfo = New-Object System.Diagnostics.ProcessStartInfo
$startInfo.FileName = Join-Path $ProjectRoot ".venv\Scripts\python.exe"
$startInfo.Arguments = "-X utf8 -c `"import base64; from japan_tire_news.stdio import configure_utf8_stdio; configure_utf8_stdio(); print(base64.b64decode('7ZWc6rWt7YOA7J2065SUUiBNNjM1').decode('utf-8'))`""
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
    throw "Failed to start direct UTF-8 stdout regression process."
}

$stdoutTask = $process.StandardOutput.ReadToEndAsync()
$stderrTask = $process.StandardError.ReadToEndAsync()
$process.WaitForExit()

$stdout = $stdoutTask.Result.Trim()
$stderr = $stderrTask.Result.Trim()

if ($process.ExitCode -ne 0) {
    throw "Direct UTF-8 stdout regression process exited with code $($process.ExitCode): $stderr"
}

if ($stdout -ne $Expected) {
    throw "Direct UTF-8 stdout was corrupted. Expected '$Expected' but got '$stdout'."
}

Write-Output "Direct UTF-8 stdout regression passed."
