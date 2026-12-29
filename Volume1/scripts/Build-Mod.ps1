#Requires -Version 5.1
param(
    [string]$GamePath = 'Q:\SteamLibrary\steamapps\common\Battlefield 1',
    [string]$FrostyDir = (Join-Path $env:LOCALAPPDATA 'BF1Emperor\OfflineModCheck-20261217\Frosty'),
    [string]$OutDir,
    [Parameter(Mandatory=$true)][ValidateRange(1,8)][int]$Number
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
    function Title($name, $desc) {
        $script:zhName = '{0:00}-{1}' -f $Number,$name
        # Frosty 1.0.6.3 reads metadata as single-byte text. Keep Chinese in filenames and the guide.
        $details = @(
            @('Pocket Swarm', 'Kolibri. 48 rounds, five pellets per shot, full auto at 720 RPM.'),
            @('Four of a Kind', 'Model 1900. Eight shells with single or four-round burst. 18 pellets or twin slugs.'),
            @('Triple Volley', 'Crossbow. Six rounds with three-shot burst and single fire, HE and frag.'),
            @('Triangulation', 'Spotting flare. Three shots, 55 m sweeps and 38 seconds per flare.'),
            @('Field Hospital', 'Medic crate. Expanding 20 m healing zone with 8 m resupply.'),
            @('Hot Springs', 'Ammo crate. Resupply within 24 m and heal within 9 m.'),
            @('Second Wind', 'Syringe. Short refill and revive cooldowns. Full starting health.'),
            @('Home Run', 'Shovel. 155 base damage and a much stronger finishing impulse.')
        )
        $proj.ModSettings.Title = ('Field Lab {0:00} - {1}' -f $Number,$details[$Number-1][0])
        $proj.ModSettings.Description = $details[$Number-1][1]
        Write-Output $desc
        $proj.ModSettings.Category = 'Weapons'
        $proj.ModSettings.Author = 'Afires'
        $proj.ModSettings.Version = '1.0.0'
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
        Require ($r.ReloadType.ToString() -like 'rtMagazine*' -and $r.ReloadTimerArray.Count -eq 3) 'reload layout'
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
    function Supply($unit, $start, $max, $time, $rate, $cap) {
        $unit.Radius=[single]$start
        $unit.MaxRadius=[single]$max
        $unit.RadiusChangeTime=[single]$time
        $unit.SupplyIncSpeed=[single]$rate
        $unit.SupplyPointsCapacity=[single]$cap
        $unit.InfiniteCapacity=$true
    }
    $proj=[Frosty.Core.FrostyProject]::new()
    switch($Number){
        1 {
            Title '蜂鸟风暴' 'Kolibri 全自动微型霰弹。48 发，每发 5 弹丸，720 RPM，空仓 1.45 秒。'
            $dir='gameplay/weapons/sidearms/kolibri'
            $a=Asset "$dir/kolibri"
            $f=Fire $a
            Require ($f.FireLogic.FireLogicType.ToString() -eq 'fltSingleFire' -and $f.Shot.NumberOfBulletsPerShell -eq 1) 'Kolibri'
            Mag $f 8 48 6 1.45
            $f.FireLogic.FireLogicType='fltAutomaticFire'
            $f.FireLogic.RateOfFire=720
            $f.FireLogic.RateOfFireForBurst=720
            $f.Shot.NumberOfBulletsPerShell=5
            Save-Asset $a
            Sync-Display $a @("$dir/u_kolibri") 8
        }
        2 {
            Title '四响礼炮' 'Model 1900 八发弹仓。保留单发，可切四连发。普通版每发 18 丸，独头弹版每发双弹。'
            $dir='gameplay/weapons/shotguns/remingtonmodel1900'
            $a=Asset "$dir/remingtonmodel1900"
            $functions=@(Obj $a FiringFunctionData)
            Require ($functions.Count -eq 2) 'Model 1900 variants'
            foreach($f in $functions){
                Require ($f.FireLogic.FireLogicTypeArray[0].ToString() -eq 'fltBurstFire' -and $f.Shot.NumberOfBulletsPerShell -in 1,12) 'barrel selector'
                Mag $f 2 8 6 1.7
                $f.Shot.NumberOfBulletsPerShell=if($f.Shot.NumberOfBulletsPerShell -eq 12){18}else{2}
                $f.Shot.NumberOfBulletsPerBurst=4
                $f.FireLogic.RateOfFireForBurst=600
            }
            Save-Asset $a
            Sync-Display $a @("$dir/u_remingtonmodel1900","$dir/u_remingtonmodel1900_wep_slug") 2
        }
        3 {
            Title '三连弩' '支援兵十字弩。破片与高爆共用六发弹仓，默认三连发，可切单发。自动补充延迟 8 秒。'
            $dir='xpack0/gameplay/weapons/gadgets/support/crossbow'
            $a=Asset "$dir/crossbowgrenadelauncher"
            $f=Fire $a
            Require ($f.Ammo.AutoReplenishMagazine -and $f.FireLogic.FireLogicTypeArray.Count -eq 0) 'crossbow'
            Mag $f 1 6 3 1.8
            $f.Ammo.AutoReplenishDelay=8
            $single=$f.FireLogic.FireLogicType
            $f.FireLogic.FireLogicType='fltBurstFire'
            $f.FireLogic.FireLogicTypeArray.Add($single)
            $f.FireLogic.RateOfFireForBurst=300
            $f.Shot.NumberOfBulletsPerBurst=3
            Save-Asset $a
            Sync-Display $a @("$dir/u_crossbow","$dir/u_crossbow_he") 1
        }
        4 {
            Title '三角星图' '索敌信号枪三发连射，最多三枚同时存在。每枚半径 55 米，持续 38 秒，扫描士兵、载具和地雷。'
            $dir='gameplay/gadgets/scout/flaregun'
            $a=Asset "$dir/flaregun"
            $p=Asset "$dir/flare_projectile"
            $f=Fire $a
            Require ($p.FileGuid -eq $f.Shot.ProjectileData.External.FileGuid) 'spotting flare'
            Mag $f 1 3 3 1.65
            $z=Obj $p FlareEntityData
            $z.MaxCount=3
            $z.TimeToLive=38
            $sweep=Obj $p RadarSweepComponentData
            Require ($sweep.ControllableSweepRadius -eq 30 -and $sweep.MineSweepRadius -eq 30) 'radar'
            $sweep.ControllableSweepRadius=55
            $sweep.MineSweepRadius=55
            Save-Asset $a
            Save-Asset $p
            Sync-Display $a @("$dir/u_flaregun") 1
        }
        {$_ -in 5,6} {
            $medic=$Number -eq 5
            if ($medic){
                Title '急救帐篷' '医疗箱在 3 秒内从 8 米扩张到 20 米，持续治疗，内圈 8 米补弹。仅供己方，仍能被摧毁。'
                $dir='gameplay/gadgets/medic/medicbag'
                $a=Asset "$dir/medicbag_projectile"
                $w=Asset "$dir/medicbag"
            } else {
                Title '弹药温泉' '弹药箱 24 米高速补给，9 米内还能恢复生命。仅供己方，仍能被摧毁。'
                $dir='gameplay/gadgets/support/ammocrate'
                $a=Asset "$dir/ammocrate_projectiles"
                $w=Asset "$dir/ammocrate"
            }
            Require ((Fire $w).Shot.ProjectileData.External.FileGuid -eq $a.FileGuid) 'infantry box'
            $box=Obj $a SupplySphereEntityData
            $d=$box.SupplyData
            $hp=$d.Healing.Internal
            $ammo=$d.Ammo.Internal
            Require ($box.Health -eq 60 -and $box.IsDestructible -and $hp -and $ammo) 'supply structure'
            $box.Health=155
            $d.TeamSpecific=$true
            $d.ExcludeSelf=$false
            $d.ExcludeSuppressedSoldierTime=0
            $ammo.SpeedUpAutoReplenish=$true
            if ($medic) {
                $d.ExcludeDamagedSoldierTime=[single]0.35
                Supply $hp 8 20 3 42 1500
                Supply $ammo 8 8 0 1.5 40
                # Preserve the stock crate's exclusion for mortar call-ins.
                $src=Obj (Asset 'gameplay/gadgets/support/ammocrate/ammocrate_projectiles') SupplySphereEntityData
                foreach($cls in $src.SupplyData.Ammo.Internal.IgnoredWeaponClasses){$ammo.IgnoredWeaponClasses.Add($cls)}
            } else {
                Supply $hp 9 9 0 14 500
                Supply $ammo 24 24 0 5 100
            }
            Save-Asset $a
        }
        7 {
            Title '闪电急救' '医疗针筒补充延迟降到 0.65 秒，救援动作冷却 0.25 秒，复活初始生命比例为 100%。不改 AI 救援决策。'
            $a=Asset 'gameplay/gadgets/medic/syringe/syringe'
            $z=Obj $a DefibrillatorWeaponData
            $f=Fire $a
            Require ($z.DefibActionCooldownTime -eq 0.75 -and $f.Ammo.AutoReplenishMagazine) 'syringe'
            $f.Ammo.AutoReplenishDelay=[single]0.65
            foreach($v in @($z,$z.UpgradeWeaponData)){
                $v.AttackTime=[single]0.22
                $v.FullHealthTime=[single]0.25
                $v.InitialStartHealth=[single]1
                $v.DefibActionCooldownTime=[single]0.25
            }
            Save-Asset $a
        }
        8 {
            Title '本垒打' '工兵铲基础伤害 155，强化命中冲量与致命一击冲量。保留原近战判定和处决动作。'
            $dir='gameplay/gadgets/melee/shovel'
            $a=Asset "$dir/shovel"
            $p=Asset "$dir/shovel_projectile"
            $b=Obj $p BulletEntityData
            Require ($b.StartDamage -eq 55 -and (Fire $a).Shot.ProjectileData.External.FileGuid -eq $p.FileGuid) 'shovel hit'
            $b.StartDamage=155
            $b.EndDamage=155
            $b.ImpactImpulse=380
            (Obj $a MeleeWeaponData).KillingBlowImpulse=520
            Save-Asset $p
            Save-Asset $a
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