<#
  Windows Task Scheduler Registration Template (NOT ACTIVATED — requires Owner approval + authenticated `agy` CLI)
  Cadence: Hourly at minute :20 Asia/Jakarta (+07:00), staggered +10m after ChatGPT :10 WIB.
  Requires Windows machine TZ set to SE Asia Standard Time (UTC+07:00) or UTC-adjusted trigger.
#>

# DO NOT RUN until Owner explicitly approves automation activation.
$TaskName = "FSR-Local-Engineering-Agent"
$PythonExe = "python.exe"
$RunnerScript = "$env:LOCALAPPDATA\fsr-automation\fsr_automation.py"
$Args = "run-once --mode REVIEW_ONLY --invoke-agent --model gemini-3.1-pro-high --print-timeout 15m --timeout-sec 960"

$Action = New-ScheduledTaskAction -Execute $PythonExe -Argument "`"$RunnerScript`" $Args"
$Trigger = New-ScheduledTaskTrigger -Once -At ([DateTime]::Today.AddHours((Get-Date).Hour + 1).AddMinutes(20)) `
    -RepetitionInterval (New-TimeSpan -Hours 1)
$Settings = New-ScheduledTaskSettingsSet `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 17) `
    -StartWhenAvailable:$false

Write-Host "Template prepared for $TaskName (not registered). To register when approved:"
Write-Host "Register-ScheduledTask -TaskName $TaskName -Action `$Action -Trigger `$Trigger -Settings `$Settings"
