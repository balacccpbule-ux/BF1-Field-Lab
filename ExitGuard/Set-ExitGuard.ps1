#Requires -Version 7.0
param([Parameter(Mandatory=$true)][ValidateSet('On','Off')][string]$Mode)
$ErrorActionPreference='Stop'
$root='Q:\BF1Launcher\MSK-5161504'
$guard=Join-Path $PSScriptRoot 'run\BF1ExitGuard.exe'
$direct=Join-Path $root 'bf1_no_drm.exe'
$desk=Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) '战地1 离线人机版.lnk'
if(!(Test-Path -LiteralPath $desk -PathType Leaf)){throw 'Offline shortcut is missing'}
$shell=New-Object -ComObject WScript.Shell
$link=$shell.CreateShortcut($desk)
$old=$link.TargetPath
$pack=$link.Arguments
$icon=$link.IconLocation
$hot=$link.Hotkey
$description=$link.Description
$window=$link.WindowStyle
if($old -notin @($guard,$direct) -or $link.WorkingDirectory -ne $root -or $pack -notin @('-dataPath "./ModData/EmperorV2"','-dataPath "./ModData/EmperorV2-P3"','-dataPath "./ModData/EmperorV3"')){throw 'Shortcut was changed separately'}
$target=if($Mode -eq 'On'){$guard}else{$direct}
if(!(Test-Path -LiteralPath $target -PathType Leaf)){throw "Missing $target"}
if($Mode -eq 'On' -and (Get-FileHash -LiteralPath $guard).Hash -ne (Get-Content -LiteralPath "$PSScriptRoot\run\installed.sha256" -Raw).Trim()){throw 'Guard version mismatch'}
$backup=Join-Path $PSScriptRoot 'before-guard.lnk.bak'
if($old -eq $direct -and !(Test-Path -LiteralPath $backup)){Copy-Item -LiteralPath $desk -Destination $backup}
function Write-OfflineTarget([string]$path) {
    $link.TargetPath=$path
    $link.WorkingDirectory=$root
    $link.Arguments=$pack
    $link.IconLocation=$icon
    $link.WindowStyle=$window
    $link.Description=$description
    if($hot){$link.Hotkey=$hot}
    $link.Save()
}
if($old -ne $target) {
    try{
        Write-OfflineTarget $target
        $test=$shell.CreateShortcut($desk)
        if($test.TargetPath -ne $target -or $test.WorkingDirectory -ne $root -or $test.Arguments -cne $pack -or $test.IconLocation -ne $icon -or $test.WindowStyle -ne $window -or $test.Hotkey -ne $hot -or $test.Description -ne $description){throw 'Shortcut readback mismatch'}
    }catch{
        Write-OfflineTarget $old
        throw
    }
}
"Verified exit protection $Mode, unchanged pack selection $pack"
