#Requires -Version 7.0
param([Parameter(Mandatory=$true)][ValidateSet('On','Off')][string]$Mode)
$ErrorActionPreference='Stop'
$live='Q:\BF1Launcher\MSK-5161504\ModData\EmperorV2'
$original='Q:\BF1Launcher\OneLifeArsenal\EmperorV2-before-FieldLab'
$enhanced='Q:\BF1Launcher\OneLifeArsenal\MSK04-FieldLabVerified'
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
function Confirm-FieldSet([string]$Root,[string]$Expected) {
    $ref=[IO.File]::ReadAllLines((Join-Path $checks ($Expected+'.txt')))
    $actual=Get-FieldManifest $Root
    if ($actual.Count -ne $ref.Count -or (Compare-Object $ref $actual)) {
        throw "Data changed at $Root. Review installation before switching."
    }
}
function Confirm-GameStopped {
    if(Get-Process -Name 'bf1*','battlefield1*' -ErrorAction SilentlyContinue) {throw "Exit Battlefield 1 first"}
}
Confirm-GameStopped
foreach($parent in @('Q:\BF1Launcher','Q:\BF1Launcher\MSK-5161504','Q:\BF1Launcher\MSK-5161504\ModData','Q:\BF1Launcher\OneLifeArsenal')){
    $dir=Get-Item -LiteralPath $parent
    if(!$dir.PSIsContainer -or $dir.FullName -cne $parent -or $dir.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Unexpected directory $parent"}
}
if($Mode -eq 'On'){
    $src=$enhanced; $dest=$original; $old='before'; $wanted='after'
}else{
    $src=$original; $dest=$enhanced; $old='after'; $wanted='before'
}
if(Test-Path -LiteralPath $dest){
    if(!(Test-Path -LiteralPath $src)){
        Confirm-FieldSet $live $wanted
        Confirm-FieldSet $dest $old
        "Field Lab already $Mode";return
    }
    throw "Cannot overwrite $dest"
}
Confirm-FieldSet $live $old
Confirm-FieldSet $src $wanted
Confirm-GameStopped
[IO.Directory]::Move($live,$dest)
try {
    [IO.Directory]::Move($src,$live)
    Confirm-FieldSet $live $wanted
    Confirm-FieldSet $dest $old
} catch {
    if([IO.Directory]::Exists($live) -and ![IO.Directory]::Exists($src)){[IO.Directory]::Move($live,$src)}
    if(![IO.Directory]::Exists($live)){[IO.Directory]::Move($dest,$live)}
    throw
}
"Verified Field Lab $Mode in $live"
"Preserved $dest"