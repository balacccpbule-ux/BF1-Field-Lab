[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$ErrorActionPreference = 'Stop'

try {
    $OutDir=Join-Path (Split-Path $PSScriptRoot -Parent) 'projects';$FrostyDir=(Join-Path $env:LOCALAPPDATA 'BF1Emperor\OfflineModCheck-20261217\Frosty'); $GamePath='Q:\SteamLibrary\steamapps\common\Battlefield 1'
    $sdk = (Resolve-Path -LiteralPath $FrostyDir).Path
    if (!(Test-Path -LiteralPath (Join-Path $sdk 'FrostySdk.dll'))) {
        throw "Missing FrostySdk.dll in $sdk (requires Frosty Mod Manager 1.0.6.3)"
    }
    if (!(Test-Path -LiteralPath (Join-Path $GamePath 'Data'))) {
        throw "Invalid Battlefield 1 GamePath: $GamePath"
    }
    [void][IO.Directory]::CreateDirectory($OutDir)
    $OutDir = (Resolve-Path -LiteralPath $OutDir).Path

    $cfgPath = Join-Path $sdk 'offline-check.json'
    if (!(Test-Path -LiteralPath $cfgPath)) {
        [IO.File]::WriteAllText($cfgPath, '{}')
    }

    Set-Location -LiteralPath $sdk
    [Environment]::CurrentDirectory = $sdk
    foreach ($f in @('ThirdParty/Newtonsoft.Json.dll','FrostyHash.dll','FrostySdk.dll','Profiles/BF1SDK.dll','FrostyCore.dll','FrostyModSupport.dll','FrostyModManager.exe')) {
        [void][Reflection.Assembly]::LoadFrom((Join-Path $sdk $f))
    }
    [void][FrostySdk.ProfilesLibrary]::Initialize([FrostySdk.Profile[]]@())
    [void][FrostySdk.ProfilesLibrary]::Initialize('bf1')
    Add-Type -TypeDefinition 'using System;using System.Reflection;public class BfResolve{public static void Set(Assembly bf){AppDomain.CurrentDomain.AssemblyResolve+=(s,a)=>a.Name.Split((char)44)[0]=="EbxClasses"?bf:null;}}'
    [BfResolve]::Set([Reflection.Assembly]::LoadFrom((Join-Path $sdk 'Profiles/BF1SDK.dll')))
    [FrostySdk.TypeLibrary]::Initialize($true)

    $fs = [FrostySdk.FileSystem]::new($GamePath)
    foreach ($s in [FrostySdk.ProfilesLibrary]::Sources) { $fs.AddSource($s.Path, $s.SubDirs) }
    $fs.Initialize($null)
    $rm = [FrostySdk.Managers.ResourceManager]::new($fs); $rm.Initialize()
    $am = [FrostySdk.Managers.AssetManager]::new($fs, $rm); $am.Initialize($false, $null)
    if ($fs.Head -ne 1386013) { throw "Unexpected Battlefield 1 patch head: $($fs.Head) (expected 1386013)" }

    [Frosty.Core.App]::AssetManager = $am
    [Frosty.Core.App]::FileSystem = $fs
    [Frosty.Core.App]::ResourceManager = $rm
    [Frosty.Core.Config]::Load($cfgPath)
    [Frosty.Core.App]::PluginManager = [Frosty.Core.PluginManager]::new($null, [Frosty.Core.PluginManagerType]::Editor)

    Add-Type -TypeDefinition 'public class TypeMatch{public static bool Is(object o,string name){return o!=null&&o.GetType().Name==name;}}'
    function Obj($a, $name) { $a.Objects | Where-Object { [TypeMatch]::Is($_, $name) } }
    function Fire($a) { (Obj $a SoldierWeaponData).WeaponFiring.Internal.PrimaryFire.Internal }
    function Asset($name) {
        $e = $am.GetEbxEntry([string]$name)
        if (!$e) { throw "Asset missing: $name" }
        $am.GetEbx($e, $false)
    }
    function Save-Asset($a) {
        $name = ([string]$a.RootObject.Name).ToLowerInvariant()
        $am.ModifyEbx($name, $a)
        Write-Output "Edit $name"
    }


$files=@(Get-ChildItem $OutDir -Filter '*.fbproject')
if ($files.Count -ne 8) {throw 'project count'}
foreach($project in $files){
    $proj=[Frosty.Core.FrostyProject]::new()
    if(!$proj.Load($project.FullName)){throw $project.Name}
    $mod=[Frosty.Core.Mod.FrostyMod]::new($project.FullName.Replace('projects','release').Replace('.fbproject','.fbmod'))
    if ($mod.ModDetails.Title -notlike 'Field Lab *' -or ($mod.ModDetails.Title -cne $proj.ModSettings.Title) -or $mod.ModDetails.Title -match '[^\x20-\x7E]' -or $mod.ModDetails.Description -cne $proj.ModSettings.Description){throw "metadata mismatch $($project.Name)"}
    "PASS $($project.Name)  $($mod.ModDetails.Title)"
}
}catch{$_.Exception.ToString();$_.ScriptStackTrace;exit 1}