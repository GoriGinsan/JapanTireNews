param(
    [string]$TaskName = "JapanTireNewsHourly"
)

$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$ScriptPath = Join-Path $ProjectRoot "scripts\run_once.ps1"
$Utf8Bootstrap = @(
    '$env:PYTHONIOENCODING = "utf-8:replace"',
    '$env:PYTHONUTF8 = "1"',
    '$utf8NoBom = [System.Text.UTF8Encoding]::new($false)',
    'try { [Console]::InputEncoding = $utf8NoBom } catch {}',
    'try { [Console]::OutputEncoding = $utf8NoBom } catch {}',
    '$OutputEncoding = $utf8NoBom',
    "& `"$ScriptPath`""
) -join "; "
$Action = New-ScheduledTaskAction -Execute "cmd.exe" -Argument "/d /c chcp 65001>nul && powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $Utf8Bootstrap"
$Trigger = 9..18 | ForEach-Object {
    New-ScheduledTaskTrigger -Daily -At ("{0:00}:00" -f $_)
}
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew

Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Settings $Settings -Description "Collect tire market news and post relevant items to Microsoft Teams." -Force

Write-Host "Registered scheduled task: $TaskName"
