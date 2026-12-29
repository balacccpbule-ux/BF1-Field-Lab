$ErrorActionPreference='Stop'
$guard=$PSScriptRoot
$install="$guard\run"
$s='Q:\BF1Launcher\MSK-5161504'
$desk=Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) '战地1 离线人机版.lnk'
$link=(New-Object -ComObject WScript.Shell).CreateShortcut($desk)
if($link.TargetPath -ne "$install\BF1ExitGuard.exe" -or $link.Arguments -ne '-dataPath "./ModData/EmperorV2-P3"' -or $link.WorkingDirectory -ne $s){throw 'Desktop entry does not include exit recovery with the current mod set.'}
if((Get-FileHash "$guard\bin\BF1ExitGuard.exe").Hash -ne (Get-FileHash $link.TargetPath).Hash){throw 'Guard binary differs'}
"PASS protected desktop link"