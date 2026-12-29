param([int[]] $Numbers=(1..8))
$ErrorActionPreference='Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
foreach($num in $Numbers){
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Build-Mod.ps1') -Number $num
    if($LASTEXITCODE -ne 0){throw "Failed recipe $num"}
}