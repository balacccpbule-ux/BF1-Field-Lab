#Requires -Version 5.1
param(
    [string]$GamePath = 'Q:\SteamLibrary\steamapps\common\Battlefield 1',
    [string]$FrostyDir = (Join-Path $env:LOCALAPPDATA 'BF1Emperor\OfflineModCheck-20261217\Frosty'),
    [string]$OutDir,
    [Parameter(Mandatory=$true)][ValidateRange(10,16)][int]$Number
)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$ErrorActionPreference = 'Stop'

try {
    if (!$OutDir) { $OutDir=Join-Path (Split-Path $PSScriptRoot -Parent) 'release' }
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

    function Require($truth, $what) {
        if (!$truth) { throw "Unexpected BF1 data: $what" }
    }

    $proj=[Frosty.Core.FrostyProject]::new()
    $proj.ModSettings.Author='Afires'
    $proj.ModSettings.Version='2.0.0'
    $proj.ModSettings.Category='Weapons'
    function Label($name,$slug,$desc) {
        $script:zhName="$Number-$name"
        $proj.ModSettings.Title="Field Lab $Number - $slug"
        $proj.ModSettings.Description=$desc
    }
    function Mag($fn,$stock,$capacity,$count,$secs) {
        $l = $fn.FireLogic
        Require ($fn.Ammo.MagazineCapacity -eq $stock -and $l.ReloadInfoArray.Count -eq 1) 'magazine'
        $fn.Ammo.MagazineCapacity=$capacity
        $fn.Ammo.NumberOfMagazines=$count
        $l.ClosedBolt=$false
        $l.ForceReloadActionOnFireTrigger=$false
        $l.HoldOffReloadUntilFireRelease=$false
        $r=$l.ReloadInfoArray[0]
        Require ($r.ReloadType.ToString() -like 'rtMagazine*' -and $r.ReloadTimerArray.Count -in 3,4) 'reload layout'
        $factor=$secs/$r.ReloadTime
        for($i=0;$i -lt $r.ReloadTimerArray.Count;$i++){
            $r.ReloadTimerArray[$i]=[single]($r.ReloadTimerArray[$i]*$factor)
        }
        $r.ReloadTime=[single]$secs
        if($r.ReloadTimeBulletsLeft -gt 0){$r.ReloadTimeBulletsLeft=[single]($secs*0.86)}
    }
    function Sync-Display($gun,$paths,$stock) {
        $fn=Fire $gun
        foreach ($p in $paths) {
            $ui=Asset $p
            $wd=$ui.RootObject.WeaponData
            Require ($ui.RootObject.NonStreamedBlueprint.External.FileGuid -eq $gun.FileGuid -and $wd.MagCapacity -eq $stock) $p
            $wd.MagCapacity=$fn.Ammo.MagazineCapacity
            $wd.MagCount=$fn.Ammo.NumberOfMagazines
            Save-Asset $ui
        }
    }
    function Reserve($f,$seconds,$reserve){
        $f.Ammo.AutoReplenishMagazine=$true
        $f.Ammo.AutoReplenishWhenInactive=$true
        $f.Ammo.AutoReplenishDelay=[single]$seconds
        $f.Ammo.AutoReplenishMagazinesForPassiveReplenish=$reserve
    }
    switch($Number) {
        10 {
            Label '沙暴发条' 'Wind Up' 'Automatico M1918. 50 round drum, 1080 RPM. Passive reserve refill with 5 s delay.'
            $dir='gameplay/weapons/smg/berettam1918'
            $a=Asset "$dir/berettam1918"
            $f=Fire $a
            Require ($f.FireLogic.RateOfFire -eq 900 -and $f.Ammo.NumberOfMagazines -eq 6) 'Automatico'
            Mag $f 25 50 5 1.35
            $f.FireLogic.RateOfFire=1080
            $f.FireLogic.RateOfFireForBurst=1080
            Reserve $f 5 2
            Save-Asset $a
            Sync-Display $a @("$dir/u_berettam1918","$dir/u_berettam1918_wep_stability","$dir/u_berettam1918_wep_trench","$dir/u_berettam1918_wep_burst") 25
        }
        11 {
            Label '双子星' 'Gemini' 'RSC 1917. Twelve rounds, default two-shot burst, selectable semi-auto. Retains recoil.'
            $dir='xpack1/gameplay/weapons/rsc1917'
            $a=Asset "$dir/rsc1917"
            $modes=@(Obj $a FiringFunctionData)
            Require ($modes.Count -eq 2) 'RSC'
            foreach ($f in $modes){
                Mag $f 6 12 8 1.65
                $l=$f.FireLogic
                $l.FireLogicTypeArray.Add($l.FireLogicType)
                $l.FireLogicType='fltBurstFire'
                $l.RateOfFireForBurst=650
                $f.Shot.NumberOfBulletsPerBurst=2
            }
            Save-Asset $a
            Sync-Display $a @("$dir/u_rsc1917","$dir/u_rsc1917_wep_range") 6
        }
        12 {
            Label '日蚀双弹仓' 'Eclipse' 'Burton LMR. 64 rounds. Normal feed at 1000 RPM. Secondary feed fires two projectiles per round at 500 RPM.'
            $dir='y201/gameplay/weapons/winchesterburtonlmg'
            $a=Asset "$dir/winchesterburton"
            $modes=@(Obj $a FiringFunctionData)
            Require ($modes.Count -eq 2) 'Burton'
            foreach ($f in $modes){
                Mag $f 20 64 5 1.9
                if ($f -eq (Fire $a)) {
                    $f.FireLogic.RateOfFire=1000
                } else {
                    $f.FireLogic.RateOfFire=500
                    $f.Shot.NumberOfBulletsPerShell=2
                }
            }
            Save-Asset $a
            Sync-Display $a @("$dir/u_winchesterburton_wep_incendiary","$dir/u_winchesterburton_wep_optical","$dir/u_winchesterburton_wep_trench") 20
        }
        13 {
            Label '火星快拔' 'Five Card Draw' 'Mars Automatic. 15 rounds. Default semi-auto or five-shot burst. Short tactical reload.'
            $dir='gameplay/weapons/sidearms/marsautopistol'
            $a=Asset "$dir/marsautopistol"
            $f=Fire $a
            Mag $f 11 15 6 1.25
            Require ($f.FireLogic.FireLogicType.ToString() -eq 'fltSingleFire') 'Mars'
            $f.FireLogic.FireLogicType='fltBurstFire'
            $burst=$f.FireLogic.FireLogicType
            $f.FireLogic.FireLogicType='fltSingleFire'
            $f.FireLogic.FireLogicTypeArray.Add($burst)
            $f.FireLogic.RateOfFireForBurst=780
            $f.FireLogic.RateOfFire=255
            $f.Shot.NumberOfBulletsPerBurst=5
            Save-Asset $a
            Sync-Display $a @("$dir/u_marsautopistol") 11
        }
        14 {
            Label '绿洲快递' 'Oasis Express' 'Bandage pouch. Longer assisted toss, faster treatment for nearby allies, including the user.'
            $dir='gameplay/gadgets/medic/bandages'
            $a=Asset "$dir/bandages"
            $p=Asset "$dir/bandages_projectile"
            $f=Fire $a
            Require ($f.Shot.ProjectileData.External.FileGuid -eq $p.FileGuid) 'bandage'
            $aim=Obj $a ThrowAtTargetWeaponData
            $aim.ThrowToSoldierDistance=40
            $aim.AimConeAngle=26
            $aim.MaxPitch=42
            $f.Shot.InitialSpeed.z=31
            Reserve $f 2 1
            $box=Obj $p SupplySphereEntityData
            $q=$box.SupplyData
            $q.ExcludeSelf=$false
            $q.TeamSpecific=$true
            $q.ExcludeDamagedSoldierTime=[single]0.25
            $heal=$q.Healing.Internal
            $heal.DistributeHealingOverTime=50
            $heal.Radius=[single]1.25
            $heal.MaxRadius=4
            $heal.RadiusChangeTime=[single]0.45
            $heal.SupplyPointsCapacity=300
            Save-Asset $a
            Save-Asset $p
        }
        15 {
            Label '弹珠台' 'Pinball' 'Mini grenade. High bounce, three charges, eight-second replenishment delay. Stock blast damage.'
            $dir='gameplay/gadgets/grenades/mini'
            $a=Asset "$dir/minigrenade"
            $p=Asset "$dir/minigrenade_projectile"
            $f=Fire $a
            Require ($f.Shot.ProjectileData.External.FileGuid -eq $p.FileGuid) 'mini grenade'
            $f.Ammo.NumberOfMagazines=3
            Reserve $f 8 1
            $q=Obj $p GrenadeEntityData
            $q.CollisionSpeedMultiplier=[single]0.77
            $q.MinBounceSpeed=[single]1.4
            $q.MaxCount=3
            Save-Asset $a
            Save-Asset $p
            Sync-Display $a @("$dir/u_minigrenade") 1
        }
        16 {
            Label '海市蜃楼' 'Mirage' 'Smoke grenade. Three charges with 14 m anti-spot radius. Keeps original smoke visuals and duration.'
            $dir='gameplay/gadgets/grenades/smoke'
            $a=Asset "$dir/smokegrenade"
            $p=Asset "$dir/smokegrenade_projectile"
            $f=Fire $a
            Require ($f.Shot.ProjectileData.External.FileGuid -eq $p.FileGuid) 'smoke'
            $f.Ammo.NumberOfMagazines=3
            Reserve $f 9 1
            $z=Obj $p BlockSpottingEntityData
            Require ($z.BlockingRadius -eq 7 -and $z.UnspotControllables) 'spotting'
            $z.BlockingRadius=14
            $z.InitialDelay=[single]0.05
            Save-Asset $a
            Save-Asset $p
            Sync-Display $a @("$dir/u_smokegrenade") 1
        }
    }
    if (!$zhName) {throw 'missing recipe'}
    $projects=Join-Path (Split-Path $OutDir -Parent) 'projects'
    [void][IO.Directory]::CreateDirectory($projects)
    $projPath=Join-Path $projects ($zhName+'.fbproject')
    $proj.Save($projPath,$true)
    $modPath=Join-Path $OutDir ($zhName+'.fbmod')
    $wr=[Frosty.Core.IO.FrostyModWriter]::new([IO.File]::Create($modPath),$null)
    try { $wr.WriteProject($proj,$false,[Threading.CancellationToken]::None) }
    finally { $wr.Dispose() }
    Write-Output "Exported $zhName"
} catch {
    $_.Exception.ToString()
    $_.ScriptStackTrace
    exit 1
}