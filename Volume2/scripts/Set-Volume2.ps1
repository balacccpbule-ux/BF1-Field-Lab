#Requires -Version 7.0
param([Parameter(Mandatory=$true)][ValidateSet("On","Off")][string]$Mode)
$ErrorActionPreference="Stop"
$s='Q:\BF1Launcher\MSK-5161504'
$active="$s\ModData\EmperorV2"
$next="$s\ModData\EmperorV2-P3"
$desk=Join-Path ([Environment]::GetFolderPath("DesktopDirectory")) "战地1 离线人机版.lnk"
$checks=Join-Path (Split-Path $PSScriptRoot -Parent) 'checks'
function Get-FieldManifest([string] $Root) {
    $dir=Get-Item -LiteralPath $Root
    if (!$dir.PSIsContainer -or $dir.FullName -cne $Root -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw "Unexpected location $Root"}
    $data=Get-Item -LiteralPath "$Root\Data"
    if($data.LinkType -ne 'SymbolicLink' -or [string]$data.Target -ne 'Q:\SteamLibrary\steamapps\common\Battlefield 1\Data' -or ![IO.Directory]::Exists("$Root\Data")){throw 'Unexpected base game data link'}
    if(@(Get-ChildItem -Force -LiteralPath $Root).Count -ne 2 -or ((Get-Item -LiteralPath "$Root\Patch").Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unexpected patch layout'}
    $rows=@("data|$($data.Target)")
    foreach($item in (Get-ChildItem -LiteralPath "$Root\Patch" -Force -Recurse | Sort-Object FullName)) {
        $rel=$item.FullName.Substring($Root.Length).ToLowerInvariant()
        if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){
            $real='Q:\SteamLibrary\steamapps\common\Battlefield 1'+$rel
            if($item.PSIsContainer -or [string]$item.Target -ne $real -or ![IO.File]::Exists($real)){throw "Unexpected link $rel"}
            $rows+="$rel|link"
        }elseif(!$item.PSIsContainer){
            $digest=(Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
            $rows+="$rel|$digest"
        }
    }
    $rows
}

$shell=New-Object -ComObject WScript.Shell
function Read-OfflineLink {
    if(!(Test-Path -LiteralPath $desk -PathType Leaf)){throw 'Desktop shortcut missing'}
    $lnk=$shell.CreateShortcut($desk)
    if($lnk.TargetPath -notin @("$s\bf1_no_drm.exe","K:\Project\BF1\BF1-Field-Lab\ExitGuard\run\BF1ExitGuard.exe") -or $lnk.WorkingDirectory -ne $s){throw 'Unexpected link target'}
    $lnk
}
$before='-dataPath "./ModData/EmperorV2"'
$after='-dataPath "./ModData/EmperorV2-P3"'
$link=Read-OfflineLink
if($link.Arguments -notin @($before,$after)){ throw 'Shortcut changed independently' }
if($Mode -eq 'On'){$dir=$next; $want=$after; $check='after.txt'}
else{$dir=$active; $want=$before; $check='before.txt'}
$ref=[IO.File]::ReadAllLines((Join-Path $checks $check))
if(Compare-Object $ref (Get-FieldManifest $dir)){throw "Resource changes detected. Verify the selected offline directory."}
$backup=Join-Path $checks 'desktop-before-volume2.lnk.bak'
if($link.Arguments -eq $before -and !(Test-Path -LiteralPath $backup)){Copy-Item -LiteralPath $desk -Destination $backup}
if($link.Arguments -ne $want){
    $old=$link.Arguments
    try{
        $link.Arguments=$want
        $link.Save()
        if((Read-OfflineLink).Arguments -ne $want){throw 'Readback mismatch'}
    }catch{
        $link.Arguments=$old
        $link.Save()
        throw
    }
}
"Verified desktop shortcut for the next start. $((Read-OfflineLink).Arguments)"
