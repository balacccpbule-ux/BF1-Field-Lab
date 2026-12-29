param([string]$Overlay='Q:\BF1Launcher\MSK-5161504\ModData\EmperorV2-P3')
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
try{
$ErrorActionPreference='Stop'; $sdk=(Join-Path $env:LOCALAPPDATA "BF1Emperor\OfflineModCheck-20261217\AuditSinaiSignals"); Set-Location -LiteralPath $sdk;[Environment]::CurrentDirectory=$sdk; foreach($f in @('ThirdParty/Newtonsoft.Json.dll','FrostyHash.dll','FrostySdk.dll','Profiles/BF1SDK.dll','FrostyCore.dll','FrostyModSupport.dll','FrostyModManager.exe')){[void][Reflection.Assembly]::LoadFrom((Join-Path $sdk $f))};[FrostySdk.ProfilesLibrary]::Initialize([FrostySdk.Profile[]]@());[FrostySdk.ProfilesLibrary]::Initialize('bf1'); Add-Type -TypeDefinition 'using System;using System.Reflection;public class BfResolve{public static void Set(Assembly bf){AppDomain.CurrentDomain.AssemblyResolve+=(s,a)=>a.Name.Split((char)44)[0]=="EbxClasses"?bf:null;}}'; [BfResolve]::Set([Reflection.Assembly]::LoadFrom((Join-Path $sdk 'Profiles/BF1SDK.dll')));[FrostySdk.TypeLibrary]::Initialize($true); $game=$Overlay;$fs=[FrostySdk.FileSystem]::new($game);foreach($s in [FrostySdk.ProfilesLibrary]::Sources){$fs.AddSource($s.Path,$s.SubDirs)}; $fs.Initialize($null);$rm=[FrostySdk.Managers.ResourceManager]::new($fs);$rm.Initialize(); $am=[FrostySdk.Managers.AssetManager]::new($fs,$rm);$am.Initialize($false,$null);
$work=Split-Path $sdk -Parent
$package=Join-Path (Split-Path $PSScriptRoot -Parent) 'release'
$loaded=@{};$expected=@{}
function Check($ok,$why){ if(!$ok){ throw "Failed $why" } }
Check ($am.GetEbxCount() -eq 122884 -and $fs.Head -eq 1386013) 'count or game version'
$count=0; $flist=Get-ChildItem $package -Filter '*.fbmod'; foreach($file in $flist){"-- "+$file.Name;$infile=$file.FullName;$buf=[io.file]::ReadAllBytes($infile); $toc=[BitConverter]::ToInt32($buf,12);$num=[BitConverter]::ToInt32($buf,20); $assets=@();$hashes=@{}; for($k=0;$k -lt $num;$k++){ $off=[BitConverter]::ToInt32($buf,$toc+16*$k)+$toc+16*$num; $len=[BitConverter]::ToInt32($buf,$toc+16*$k+8);$cas=[FrostySdk.IO.CasReader]::new([io.memorystream]::new($buf[$off..($off+$len-1)]),$null); $raw=$cas.Read();$cas.Dispose(); $ebx=[FrostySdk.IO.EbxReader]::CreateReader([io.memorystream]::new($raw),$null,$false);$asset=[FrostySdk.IO.EbxReader].GetMethod("ReadAsset").MakeGenericMethod([FrostySdk.IO.EbxAsset]).Invoke($ebx,@()); $hashes[([string]$asset.RootObject.Name).ToLower()]=[FrostySdk.Utils]::GenerateSha1([byte[]]($buf[$off..($off+$len-1)])).ToString(); $assets+=$asset;$ebx.Dispose()}; foreach($m in $assets){$assetKey=([string]$m.RootObject.Name).ToLower()
$entryName=if($assetKey -eq 'levels/mp/mp_desert/teamdeathmatch0_layer'){'levels/mp/mp_desert/teamdeathmatch0/layer0_teamdeathmatch0_layer'}else{$assetKey}
$entry=$am.GetEbxEntry($entryName); $baseGame=$am.GetEbx($entry,$false);if(!$baseGame -or $baseGame.FileGuid -ne $m.FileGuid){throw "guid mismatch: $($baseGame.FileGuid) $($m.FileGuid)"};if($entry.Sha1.ToString() -ne $hashes[$assetKey]){throw "hash mismatch $($entry.Name)"};
if($expected.ContainsKey($entry.Name)){throw "clash $($entry.Name)"}
$expected[$entry.Name]=$hashes[$assetKey]
$loaded[$entry.Name]=$baseGame
$count++
}}

Check ($count -eq 28 -and $flist.Count -eq 8) 'package count'
'PASS 8 fbmods, 28 unique GUIDs and CAS hashes'
$before=@{}; $vanilla=@{}
foreach($line in [IO.File]::ReadAllLines("$work\fieldAfter.tsv")){
   $p=$line.Split([char]9); $before[$p[0]]=$p[1]
}
foreach($line in [IO.File]::ReadAllLines("$work\fieldBase.tsv")){
   $p=$line.Split([char]9); $vanilla[$p[0]]=$p[1]
}
$untouched=0;$existing=0;$changed=0
foreach($eb in $am.EnumerateEbx()){
    $n=$eb.Name; $hash=$eb.Sha1.ToString()
    if(!$before.ContainsKey($n) -and $n -notin @('levels/mp/mp_desert/teamdeathmatch0/fieldlab_boundary','levels/mp/mp_desert/teamdeathmatch0/fieldlab_sinai','levels/mp/mp_desert/teamdeathmatch0/fieldlab_sidearm')){throw "Untracked $n"}
    if($hash -eq $before[$n]){
        if($hash -ne $vanilla[$n]){$existing++}
        $untouched++
    }else{
        if($expected[$n] -ne $hash -or $before[$n] -ne $vanilla[$n]){ throw "Conflict $n" }
        $changed++
    }
}
Check ($existing -eq 42 -and $changed -eq 28 -and $untouched -eq 122856) 'overlay difference'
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

Verify-Mag berettam1918 50 5 1.35 @('u_berettam1918','u_berettam1918_wep_stability','u_berettam1918_wep_trench','u_berettam1918_wep_burst')
$f=Fire (Gun berettam1918)
Check ($f.FireLogic.RateOfFire -eq 1080 -and $f.Ammo.AutoReplenishDelay -eq 5 -and $f.Ammo.AutoReplenishMagazine) 'Automatico'
Verify-Mag rsc1917 12 8 1.65 @('u_rsc1917','u_rsc1917_wep_range')
foreach($f in (Obj (Gun rsc1917) FiringFunctionData)){Check ($f.Shot.NumberOfBulletsPerBurst -eq 2 -and $f.FireLogic.FireLogicType.ToString() -eq 'fltBurstFire' -and $f.FireLogic.FireLogicTypeArray[0].ToString() -eq 'fltSingleFire') 'RSC'}
Verify-Mag winchesterburton 64 5 1.9 @('u_winchesterburton_wep_incendiary','u_winchesterburton_wep_optical','u_winchesterburton_wep_trench')
$b=Gun winchesterburton
foreach($f in (Obj $b FiringFunctionData)){if($f -eq (Fire $b)){Check ($f.FireLogic.RateOfFire -eq 1000) 'Burton primary'}else{Check ($f.Shot.NumberOfBulletsPerShell -eq 2 -and $f.FireLogic.RateOfFire -eq 500) 'Burton secondary'}}
Verify-Mag marsautopistol 15 6 1.25 @('u_marsautopistol')
$f=Fire (Gun marsautopistol)
Check ($f.Shot.NumberOfBulletsPerBurst -eq 5 -and $f.FireLogic.FireLogicTypeArray[0].ToString() -eq 'fltBurstFire') 'Mars'
$heal=(Obj (Gun bandages_projectile) SupplySphereEntityData).SupplyData
Check ($heal.TeamSpecific -and !$heal.ExcludeSelf -and $heal.Healing.Internal.MaxRadius -eq 4 -and (Obj (Gun bandages) ThrowAtTargetWeaponData).ThrowToSoldierDistance -eq 40) 'bandages'
Check ((Obj (Gun minigrenade_projectile) GrenadeEntityData).CollisionSpeedMultiplier -gt 0.75 -and (Fire (Gun minigrenade)).Ammo.NumberOfMagazines -eq 3) 'mini'
Check ((Obj (Gun smokegrenade_projectile) BlockSpottingEntityData).BlockingRadius -eq 14 -and (Fire (Gun smokegrenade)).Ammo.NumberOfMagazines -eq 3) 'smoke'
'PASS all seven loadout modifications'

$folder=Join-Path (Split-Path $PSScriptRoot -Parent) 'checks'
[void][io.directory]::CreateDirectory($folder)
$d='levels/mp/mp_desert/teamdeathmatch0'
$m=$loaded["$d/fieldlab_sinai"]
$area=$loaded["$d/fieldlab_boundary"]
$layer=$loaded["$d/layer0_teamdeathmatch0_layer"]
$map=$loaded[$d]
$reg=$loaded[$d+'_networkregistry_win32'].RootObject.Objects
$modeRef=@(Obj $layer SpatialPrefabReferenceObjectData|Where-Object {$_.Blueprint.External.FileGuid -eq $m.FileGuid})
Check ($modeRef.Count -eq 1 -and $modeRef[0].Blueprint.External.ClassGuid -eq $m.RootInstanceGuid) 'Sinai map to round'
Check (@(Obj $layer AlternateSpawnEntityData).Count -eq 128 -and $map.RootObject.LinkConnections.Count -eq 281) 'spawn and geometry links'
Check ($reg.Count -eq 184) 'offline map registry'
foreach($a in @($m,$area)) {
    $bundles=@($am.GetEbxEntry(([string]$a.RootObject.Name)).EnumerateBundles()|ForEach-Object {$am.GetBundleEntry($_).Name})
    Check ($bundles.Count -eq 1 -and $bundles[0] -eq "win32/$d") 'map-local bundle'
    foreach($z in $a.Objects){
        if(!$z.GetInstanceGuid().IsExported){continue}
        $guid=$z.GetInstanceGuid().ExportedGuid
        $rows=@($reg|Where-Object {$_.External.FileGuid -eq $a.FileGuid -and $_.External.ClassGuid -eq $guid})
        Check ($rows.Count -eq 1) "registry $guid"
    }
}
$innerAreas=@(Obj $m LogicPrefabReferenceObjectData|Where-Object {$_.Blueprint.External.FileGuid -eq $area.FileGuid})
Check ($innerAreas.Count -eq 5 -and @(Obj $area CombatAreaTriggerEntityData).Count -eq 2) 'inner zones'
foreach($t in (Obj $area CombatAreaTriggerEntityData)){Check (!$t.IsAiAllowedOutside -and $t.TimeToReturn -eq 18 -and $t.IsTeamSpecific) 'grace period'}
function KeyId($o){return [int]$o.GetInstanceGuid().InternalId}
$ringList=@()
foreach($o in $innerAreas) {
    $ll=@($m.RootObject.LinkConnections|Where-Object {$_.Source.Internal -eq $o})
    Check ($ll.Count -eq 2 -and $ll[0].TargetFieldId -eq $ll[1].TargetFieldId -and $ll[0].SourceFieldId -ne $ll[1].SourceFieldId) 'shared circle'
    $targets=@($map.RootObject.LinkConnections|Where-Object {$_.SourceFieldId -eq $ll[0].TargetFieldId})
    Check ($targets.Count -eq 1 -and $targets[0].Source.External.ClassGuid -eq $modeRef[0].GetInstanceGuid().ExportedGuid -and $targets[0].Target.External.FileGuid -eq $layer.FileGuid) 'shape link'
    $shape=@(Obj $layer VolumeVectorShapeData|Where-Object {$_.GetInstanceGuid().ExportedGuid -eq $targets[0].Target.External.ClassGuid})
    Check ($shape.Count -eq 1 -and $shape[0].IsClosed -and $shape[0].Points.Count -eq 48) 'closed ring'
    $ringList+=@{id=(KeyId $o);points=@($shape[0].Points|ForEach-Object {,@([double]$_.x,[double]$_.z)})}
}
$outer=Obj $layer VolumeVectorShapeData|Where-Object {$_.Points.Count -eq 57}
$entities=@{}
foreach($p in $m.RootObject.Objects){
    $z=$p.Internal
    $entry=@{kind=$z.GetType().Name.Replace("EntityData","").Replace("ObjectData","")}
    foreach($k in 'DefaultValue','Default','Team','Delay','TeamId','Alive','PlayerType','A','B','IncDecValue','TriggerOnPropertyChange','Realm','RunOnce','SetBestSquadSpawner','Enabled','StatEvent','MaxCount','OnlySendEventForHumanPlayers','EnableSquads','InitialZoneRandomized'){
        if($null -ne $z.$k){$entry[$k]=if($z.$k -is [enum]){$z.$k.ToString()}else{$z.$k}}
    }
    if($entry.kind -eq 'SchematicChannel'){$entry.channel=$z.Channel.External.FileGuid.ToString()}
    $entities[[string](KeyId $z)]=$entry
}
$kit=$loaded["$d/fieldlab_sidearm"]
$equip=Obj $m BFCustomizeSoldierEntityData
Check ($equip.CustomizeSoldierData.External.FileGuid -eq $kit.FileGuid -and $equip.CustomizeSoldierData.External.ClassGuid -eq $kit.RootInstanceGuid -and $equip.Realm.ToString() -eq 'Realm_Server') 'spawn equipment reference'
$def=$kit.RootObject
Check ($def.Weapons.Count -eq 1 -and $def.Weapons[0].Slot.ToString() -eq 'WeaponSlot_1' -and $def.Weapons[0].Weapon.External.FileGuid.ToString() -eq '5c57adaf-dc22-4012-86a0-1e2ec789eeeb' -and $def.RemoveAllExistingWeapons -and !$def.KeepCurrentActiveSlot -and $def.ActiveSlot.ToString() -eq 'WeaponSlot_1') 'M1911 only'
Check (@(Obj $m CharacterSpawnReferenceObjectData|Where-Object {$_.MaxCount -eq 40 -and $_.OnlySendEventForHumanPlayers}).Count -eq 2) 'deployment teams'
$gear=@(Obj $layer WeaponUnlockPickupEntityData)
Check ($gear.Count -eq 96) 'ground weapons'
foreach($w in $gear){
    $guid=$w.GetInstanceGuid().ExportedGuid
    Check (@($reg|Where-Object {$_.External.FileGuid -eq $layer.FileGuid -and $_.External.ClassGuid -eq $guid}).Count -eq 1) "pickup registry $guid"
    Check (@($layer.RootObject.Objects|Where-Object {$_.Internal -eq $w}).Count -eq 1) "layer $guid"
    Check ($w.AllowPickup -and $w.UseWeaponMesh -and $w.DisplayInMiniMap -and $w.UnspawnOnPickup -and !$w.ReplaceAllContent -and $w.InteractionRadius -gt 2.59 -and $w.Weapons.Count -eq 1 -and $w.Weapons[0].UnlockWeaponAndSlot.Slot.ToString() -eq 'WeaponSlot_0') "pickup settings $guid"
}
'PASS spawn kit only M1911, 40 per team, 96 one-use primary pickups'
$bundleList=@($am.GetEbxEntry("$d/fieldlab_sidearm").EnumerateBundles()|ForEach-Object {$am.GetBundleEntry($_).Name})
Check ($bundleList.Count -eq 1 -and $bundleList[0] -eq "win32/$d") 'map-local pistol'
$spawnIds=@(Obj $layer AlternateSpawnEntityData|ForEach-Object {$_.GetInstanceGuid().ExportedGuid.ToString()})
foreach($port in 'ac471191','cae4eb12'){
    $signed=[Convert]::ToInt32($port,16)
    $actual=@($map.RootObject.LinkConnections|Where-Object {$_.SourceFieldId -eq $signed -and $_.Source.External.ClassGuid -eq $modeRef[0].GetInstanceGuid().ExportedGuid -and $_.Target.External.FileGuid -eq $layer.FileGuid}|ForEach-Object {$_.Target.External.ClassGuid.ToString()})
    Check ($actual.Count -eq 128 -and !(Compare-Object $actual $spawnIds)) "team spawn links $port"
}
foreach($name in 'gameplay/weapons/smg/mp18/u_mp18_wep_trench','gameplay/weapons/shotguns/remingtonm10/u_remingtonm10_wep_sweeper','gameplay/weapons/lmg/madsenmg/u_madsenmg_wep_stability','gameplay/weapons/semiauto/mondragon/u_mondragon_wep_bipod','gameplay/weapons/singleaction/gewehr98/u_gewehr98_wep_longrange','gameplay/weapons/smg/berettam1918/u_berettam1918_wep_trench','gameplay/weapons/shotguns/browninga5/u_browninga5_wep_extensiontube','gameplay/weapons/lmg/huotautorifle/u_huotautorifle_wep_range'){
    $gun=$am.GetEbx($am.GetEbxEntry($name),$false)
    $ref=$gun.FileGuid
    Check ($gun -and @($gear|Where-Object {$_.Weapons[0].UnlockWeaponAndSlot.Weapon.External.FileGuid -eq $ref -and $_.Weapons[0].UnlockWeaponAndSlot.Weapon.External.ClassGuid -eq $gun.RootInstanceGuid}).Count -eq 12) "weapon $name"
    "$($ref.ToString().Substring(0,6)) $name"
}
'PASS both teams reference 128 start points each'
$friend=Obj $m FriendZoneEntityData
Check ((Obj $m AutoTeamEntityData).EnableSquads -and $friend.InitialZoneRandomized -and $friend.FriendlyWeight -lt 0 -and $friend.EnemyWeight -lt 0 -and $friend.RecentSpawnDuration -gt 0 -and $friend.RecentSpawnWeight -lt 0) 'disperse weight'
Check (@(Obj $layer AlternateSpawnEntityData|Where-Object {$_.Priority -eq 10 -and !$_.UseAsFallback -and $_.Enabled -and $_.Team.ToString() -eq 'TeamNeutral'}).Count -eq 128) 'spawn parity'
$regions=@(Obj $layer VolumeVectorShapeData|Where-Object {$_.Points.Count -eq 4})
$sectorGuids=@($map.RootObject.LinkConnections|Where-Object {$_.SourceFieldId -eq [convert]::ToInt32('f8f067fa',16)}|ForEach-Object {$_.Target.External.ClassGuid.ToString()})
Check ($regions.Count -eq 16 -and $sectorGuids.Count -eq 16 -and !(Compare-Object $sectorGuids @($regions|ForEach-Object {$_.GetInstanceGuid().ExportedGuid.ToString()}))) 'sector links'
foreach($pin in '58b20c44','99db6947'){
 Check (@($map.RootObject.LinkConnections |Where-Object {$_.SourceFieldId -eq [convert]::ToInt32($pin,16) -and $_.Target.External.ClassGuid -eq $outer.GetInstanceGuid().ExportedGuid}).Count -eq 1) 'no HQ restriction'
}
$fxs=@(Obj $m EffectReferenceObjectData)
Check ($fxs.Count -eq 99) 'signal count'
$origin=$modeRef[0].BlueprintTransform.trans
$visual=@{}
foreach($fx in $fxs){
 $fg=$fx.Blueprint.External.FileGuid.ToString()
 Check ($fg -in @('56d58543-2936-4c2c-855e-2103f4c8b933','2c485486-d7bf-46e6-93a7-66ac17398377') -and !$fx.AutoStart) 'stock flare reference'
 $pos=$fx.BlueprintTransform.trans
 $visual[[string](KeyId $fx)]=@($fg.Substring(0,2),[double]($pos.x+$origin.x),[double]($pos.z+$origin.z),[double]($pos.y+$origin.y))
}
$net=@($m.RootObject.EventConnections|Where-Object {$_.TargetType.ToString() -eq 'EventConnectionTargetType_NetworkedClient' -and $_.Target.Internal.GetType().Name -eq 'EventSplitterEntityData' -and $_.Target.Internal.Realm.ToString() -eq 'Realm_Client'})
Check ($net.Count -ge 28) 'network display and stop paths'
'PASS 16 equal-priority spawn sectors, shared opening bounds, 99 signal emitters'
$graph=@{
    signals=$visual
    regions=@($regions|ForEach-Object {$region=$_; ,@($region.Points|ForEach-Object {,@([double]$_.x,[double]$_.z)})})
    births=@(Obj $layer AlternateSpawnEntityData|ForEach-Object {$pt=$_.Transform.trans;,@([double]$pt.x,[double]$pt.z)})
    loot=@($gear|ForEach-Object {$pt=$_.Transform.trans;,@([double]$pt.x,[double]$pt.z,$_.Weapons[0].UnlockWeaponAndSlot.Weapon.External.FileGuid.ToString().Substring(0,6))})
    nodes=$entities
    rings=$ringList
    outer=@($outer.Points|ForEach-Object {,@([double]$_.x,[double]$_.z)})
    events=@($m.RootObject.EventConnections|ForEach-Object {,@((KeyId $_.Source.Internal),$_.SourceEvent.Id,(KeyId $_.Target.Internal),$_.TargetEvent.Id)})
    props=@($m.RootObject.PropertyConnections|ForEach-Object {,@((KeyId $_.Source.Internal),$_.SourceFieldId,(KeyId $_.Target.Internal),$_.TargetFieldId)})
}
[IO.File]::WriteAllText("$folder\graph.json",($graph|ConvertTo-Json -Depth 9 -Compress),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllLines("$folder\delta.tsv",[string[]]@($expected.Keys | Sort-Object | ForEach-Object {$_+[char]9+$expected[$_]}))
'PASS map-local mode and arena, 128 spawns, 96 weapons, two-team boundary links and all registry references'
"PASS $game"
}catch{$_.Exception.ToString();$_.ScriptStackTrace;exit 1}