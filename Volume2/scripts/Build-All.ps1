param([int[]] $Numbers=(9..16))
$ErrorActionPreference='Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
foreach($num in $Numbers){
    $argList=if($num -eq 9){@()}else{@('-Number',$num)}
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $(if($num -eq 9){Join-Path $PSScriptRoot 'Build-Sinai.ps1'}else{Join-Path $PSScriptRoot 'Build-Mod.ps1'}) @argList
    if($LASTEXITCODE -ne 0){throw "Failed recipe $num"}
}