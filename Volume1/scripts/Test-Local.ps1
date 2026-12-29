param([string]$Overlay='Q:\BF1Launcher\MSK-5161504\ModData\EmperorV2')
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
try{
$ErrorActionPreference='Stop'; $sdk=(Join-Path $env:LOCALAPPDATA "BF1Emperor\OfflineModCheck-20261217\AuditFieldAfter"); Set-Location -LiteralPath $sdk;[Environment]::CurrentDirectory=$sdk; foreach($f in @('ThirdParty/Newtonsoft.Json.dll','FrostyHash.dll','FrostySdk.dll','Profiles/BF1SDK.dll','FrostyCore.dll','FrostyModSupport.dll','FrostyModManager.exe')){[void][Reflection.Assembly]::LoadFrom((Join-Path $sdk $f))};[FrostySdk.ProfilesLibrary]::Initialize([FrostySdk.Profile[]]@());[FrostySdk.ProfilesLibrary]::Initialize('bf1'); Add-Type -TypeDefinition 'using System;using System.Reflection;public class BfResolve{public static void Set(Assembly bf){AppDomain.CurrentDomain.AssemblyResolve+=(s,a)=>a.Name.Split((char)44)[0]=="EbxClasses"?bf:null;}}'; [BfResolve]::Set([Reflection.Assembly]::LoadFrom((Join-Path $sdk 'Profiles/BF1SDK.dll')));[FrostySdk.TypeLibrary]::Initialize($true); $game=$Overlay;$fs=[FrostySdk.FileSystem]::new($game);foreach($s in [FrostySdk.ProfilesLibrary]::Sources){$fs.AddSource($s.Path,$s.SubDirs)}; $fs.Initialize($null);$rm=[FrostySdk.Managers.ResourceManager]::new($fs);$rm.Initialize(); $am=[FrostySdk.Managers.AssetManager]::new($fs,$rm);$am.Initialize($false,$null);
$work=Split-Path $sdk -Parent
$package=Join-Path (Split-Path $PSScriptRoot -Parent) 'release'
$loaded=@{};$expected=@{}
function Check($ok,$why){ if(!$ok){ throw "Failed $why" } }
Check ($am.GetEbxCount() -eq 122881 -and $fs.Head -eq 1386013) 'count or game version'
$count=0; $flist=Get-ChildItem $package -Filter '*.fbmod'; foreach($file in $flist){"-- "+$file.Name;$infile=$file.FullName;$buf=[io.file]::ReadAllBytes($infile); $toc=[BitConverter]::ToInt32($buf,12);$num=[BitConverter]::ToInt32($buf,20); $assets=@();$hashes=@{}; for($k=0;$k -lt $num;$k++){ $off=[BitConverter]::ToInt32($buf,$toc+16*$k)+$toc+16*$num; $len=[BitConverter]::ToInt32($buf,$toc+16*$k+8);$cas=[FrostySdk.IO.CasReader]::new([io.memorystream]::new($buf[$off..($off+$len-1)]),$null); $raw=$cas.Read();$cas.Dispose(); $ebx=[FrostySdk.IO.EbxReader]::CreateReader([io.memorystream]::new($raw),$null,$false);$asset=[FrostySdk.IO.EbxReader].GetMethod("ReadAsset").MakeGenericMethod([FrostySdk.IO.EbxAsset]).Invoke($ebx,@()); $hashes[([string]$asset.RootObject.Name).ToLower()]=[FrostySdk.Utils]::GenerateSha1([byte[]]($buf[$off..($off+$len-1)])).ToString(); $assets+=$asset;$ebx.Dispose()}; foreach($m in $assets){$entry=$am.GetEbxEntry(([string]$m.RootObject.Name).ToLower()); $baseGame=$am.GetEbx($entry,$false);if(!$baseGame -or $baseGame.FileGuid -ne $m.FileGuid){throw "guid mismatch: $($baseGame.FileGuid) $($m.FileGuid)"};if($entry.Sha1.ToString() -ne $hashes[$entry.Name]){throw "hash mismatch $($entry.Name)"};
if($expected.ContainsKey($entry.Name)){throw "clash $($entry.Name)"}
$expected[$entry.Name]=$hashes[$entry.Name]
$loaded[$entry.Name]=$baseGame
$count++
}}

Check ($count -eq 16 -and $flist.Count -eq 8) 'package count'
'PASS 8 fbmods, 16 unique GUIDs and CAS hashes'
$before=@{}; $vanilla=@{}
foreach($line in [IO.File]::ReadAllLines("$work\fieldBefore.tsv")){
   $p=$line.Split([char]9); $before[$p[0]]=$p[1]
}
foreach($line in [IO.File]::ReadAllLines("$work\fieldBase.tsv")){
   $p=$line.Split([char]9); $vanilla[$p[0]]=$p[1]
}
$untouched=0;$existing=0;$changed=0
foreach($eb in $am.EnumerateEbx()){
    $n=$eb.Name; $hash=$eb.Sha1.ToString()
    if(!$before.ContainsKey($n)){throw "Untracked $n"}
    if($hash -eq $before[$n]){
        if($hash -ne $vanilla[$n]){$existing++}
        $untouched++
    }else{
        if($expected[$n] -ne $hash -or $before[$n] -ne $vanilla[$n]){ throw "Conflict $n" }
        $changed++
    }
}
Check ($existing -eq 26 -and $changed -eq 16 -and $untouched -eq 122865) 'overlay difference'
"PASS $untouched unchanged including $existing legacy assets, $changed new"
function Gun($id){
    $matches=@($loaded.Keys|Where-Object {$_ -like "*/$id"})
    if($matches.Count -ne 1){throw $id}
    return $loaded[$matches[0]]
}
function Obj($a,$type){$a.Objects | Where-Object {$null -ne $_ -and $_.GetType().Name -eq $type}}
function Fire($a){(Obj $a SoldierWeaponData).WeaponFiring.Internal.PrimaryFire.Internal}
function Verify-Mag($id,$cap,$num,$secs,$u){
    $a=Gun $id; $f=Fire $a
    Check ($f.Ammo.MagazineCapacity -eq $cap -and $f.Ammo.NumberOfMagazines -eq $num -and [math]::Abs($f.FireLogic.ReloadInfoArray[0].ReloadTime-$secs) -lt 0.001) $id
    foreach ($variant in $u){
        $b=(Gun $variant).RootObject
        Check ($b.NonStreamedBlueprint.External.FileGuid -eq $a.FileGuid -and $b.WeaponData.MagCapacity -eq $cap -and $b.WeaponData.MagCount -eq $num) $variant
    }
}
Verify-Mag kolibri 48 6 1.45 @('u_kolibri')
$k=Fire (Gun kolibri)
Check ($k.Shot.NumberOfBulletsPerShell -eq 5 -and $k.FireLogic.RateOfFire -eq 720 -and $k.FireLogic.FireLogicType.ToString() -eq 'fltAutomaticFire') 'Kolibri'
Verify-Mag remingtonmodel1900 8 6 1.7 @('u_remingtonmodel1900','u_remingtonmodel1900_wep_slug')
$both=@(Obj (Gun remingtonmodel1900) FiringFunctionData)
Check ((($both|ForEach-Object {$_.Shot.NumberOfBulletsPerShell}|Sort-Object) -join ',') -eq '2,18') '1900 pellets'
foreach ($f in $both) {
    Check ($f.Shot.NumberOfBulletsPerBurst -eq 4 -and $f.FireLogic.RateOfFireForBurst -eq 600 -and $f.FireLogic.FireLogicTypeArray[0].ToString() -eq 'fltBurstFire' -and $f.Ammo.MagazineCapacity -eq 8) '1900'
}
Verify-Mag crossbowgrenadelauncher 6 3 1.8 @('u_crossbow','u_crossbow_he')
$x=Fire (Gun crossbowgrenadelauncher)
Check ($x.FireLogic.FireLogicType.ToString() -eq 'fltBurstFire' -and $x.FireLogic.FireLogicTypeArray[0].ToString() -eq 'fltSingleFire' -and $x.Shot.NumberOfBulletsPerBurst -eq 3 -and $x.Ammo.AutoReplenishDelay -eq 8 -and !$x.FireLogic.ForceReloadActionOnFireTrigger) 'crossbow'
Verify-Mag flaregun 3 3 1.65 @('u_flaregun')
$p=Gun flare_projectile
$z=Obj $p FlareEntityData
$rad=Obj $p RadarSweepComponentData
Check ($z.MaxCount -eq 3 -and $z.TimeToLive -eq 38 -and $rad.ControllableSweepRadius -eq 55 -and $rad.MineSweepRadius -eq 55 -and (Fire (Gun flaregun)).Shot.ProjectileData.External.FileGuid -eq $p.FileGuid) 'spotting flare'
'PASS Kolibri, Model 1900 x2, crossbow x2, spotting flare and UI capacities'
foreach($name in 'medicbag_projectile','ammocrate_projectiles'){
    $box=Obj (Gun $name) SupplySphereEntityData
    $d=$box.SupplyData
    $h=$d.Healing.Internal; $r=$d.Ammo.Internal
    Check ($box.Health -eq 155 -and $box.IsDestructible -and $d.TeamSpecific -and !$d.ExcludeSelf -and $h.InfiniteCapacity -and $r.InfiniteCapacity -and $r.SpeedUpAutoReplenish -and $r.IgnoredWeaponClasses.Count -eq 1) $name
    if($name -eq 'medicbag_projectile'){
        Check ($h.Radius -eq 8 -and $h.MaxRadius -eq 20 -and $h.RadiusChangeTime -eq 3 -and $r.Radius -eq 8 -and $h.SupplyIncSpeed -eq 42 -and $r.SupplyIncSpeed -eq 1.5) 'medic'
    }else{
        Check ($r.Radius -eq 24 -and $h.Radius -eq 9 -and $r.SupplyIncSpeed -eq 5 -and $h.SupplyIncSpeed -eq 14) 'supply'
    }
}
$defib=Obj (Gun syringe) DefibrillatorWeaponData
Check ([math]::Abs((Fire (Gun syringe)).Ammo.AutoReplenishDelay-0.65) -lt 0.001) 'syringe replenish'
foreach($def in @($defib,$defib.UpgradeWeaponData)){
    Check ($def.InitialStartHealth -eq 1 -and $def.DefibActionCooldownTime -eq 0.25 -and $def.FullHealthTime -eq 0.25) 'syringe'
}
$hit=Obj (Gun shovel_projectile) BulletEntityData
Check ($hit.StartDamage -eq 155 -and $hit.EndDamage -eq 155 -and $hit.ImpactImpulse -eq 380 -and (Obj (Gun shovel) MeleeWeaponData).KillingBlowImpulse -eq 520) 'shovel'
'PASS medic and supply boxes, syringe x2, shovel'
$mh=$am.GetEbx('gameplay/weapons/singleaction/martinihenry/martinihenry',$false)
$round=$am.GetEbx('gameplay/weapons/common/bullets/martinihenry577_450',$false)
$ex=(Obj $round BulletEntityData).Explosion.Internal
"Martini-Henry loaded capacity $((Fire $mh).Ammo.MagazineCapacity) blast $($ex.BlastDamage)"
" PASS $game"
}catch{
    $_.Exception.ToString()
    $_.ScriptStackTrace
    exit 1
}