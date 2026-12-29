#Requires -Version 5.1
param(
    [string]$GamePath = 'Q:\SteamLibrary\steamapps\common\Battlefield 1',
    [string]$FrostyDir = (Join-Path $env:LOCALAPPDATA 'BF1Emperor\OfflineModCheck-20261217\Frosty'),
    [string]$OutDir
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

function Require($truth,$what) { if(!$truth){throw "Unexpected BF1 structure: $what"} }
    $proj=[Frosty.Core.FrostyProject]::new()
    $proj.ModSettings.Author='Afires'
    $proj.ModSettings.Version='2.3.0'
    $proj.ModSettings.Category='Gameplay'
    $zhName='09-西奈沙漠-最后防线'
    $proj.ModSettings.Title='Field Lab 09 - Sinai Last Stand'
    $proj.ModSettings.Description='Sinai Desert, Team Deathmatch only. Two-team survival with a deployment lock, scattered spawns, native squads, a pistol start, ground weapons, five timed zones with red and green flares and immediate end on human death.'
    $dir='levels/mp/mp_desert/teamdeathmatch0'
    $stock='gameplay/gamemodes/teamdeathmatch/teamdeathmatch'
    $stockArea='gameplay/gamemodes/combatarea'
    $map=Asset $dir
    $layer=Asset "$dir/layer0_teamdeathmatch0_layer"
    $registry=Asset ($dir+'_networkregistry_win32')
    $mode=Asset $stock
    $bounds=Asset $stockArea
    $bundle=[int[]]@($am.GetEbxEntry($dir).EnumerateBundles())
    Require ($bundle.Count -eq 1 -and $am.GetBundleEntry($bundle[0]).Name -eq "win32/$dir") 'Sinai TDM bundle'
    $r=$mode.RootObject
    $linkLayer=$map.RootObject
    $reg=$registry.RootObject.Objects
    $oldMode=$mode.FileGuid
    $oldArea=$bounds.FileGuid
    $modeRef=@(Obj $layer SpatialPrefabReferenceObjectData | Where-Object {$_.Blueprint.External.FileGuid -eq $oldMode})
    Require ($modeRef.Count -eq 1 -and $reg.Count -eq 77 -and $r.EventConnections.Count -eq 94) 'original TDM'
    $modeRef=$modeRef[0]
    $table=@{}
    foreach($ob in $mode.Objects){ $table[[int]$ob.GetInstanceGuid().InternalId]=$ob }
    $start=$table[52]; $initial=$table[5]; $finish=$table[31]; $interface=$table[42]; $finishGate=$table[36]
    Require ($start.Channel.External.FileGuid.ToString() -eq '0beb3207-09de-11e5-aa05-c00699e33b77' -and $initial.Blueprint.External.FileGuid -eq $oldArea -and $finish.TriggerOnPropertyChange -eq $false) 'round channel'
    # Event IDs from existing BF1 data. Frostbite property names use a case-sensitive 33-XOR identifier.
    Add-Type -TypeDefinition 'public static class Slot {public static int Id(string s){int h=5381;foreach(char c in s)h=unchecked((h*33)^c);return h;}}'
    function Port([string]$s){
        if($s -match '^0x[0-9a-f]+$'){return [Convert]::ToInt32($s.Substring(2),16)}
        [Slot]::Id($s)
    }
    function Uid($i){[guid]::Parse(('215e1a90-2040-4910-b6c8-{0:000000000000}' -f $i))}
    function IP($o){[FrostySdk.Ebx.PointerRef]::new([object]$o)}
    function XP($file,$cls){
        $z=[FrostySdk.IO.EbxImportReference]::new()
        $z.FileGuid=$file; $z.ClassGuid=$cls
        [FrostySdk.Ebx.PointerRef]::new($z)
    }
    function Ref($a,$o){XP $a.FileGuid $o.GetInstanceGuid().ExportedGuid}
    function Relocate($a,$name,$base){
        $a.SetFileGuid((Uid $base)); $a.RootObject.Name=$name
        foreach($o in $a.Objects){
            $id=$o.GetInstanceGuid()
            if($id.IsExported){$o.SetInstanceGuid([FrostySdk.Ebx.AssetClassGuid]::new((Uid ($base+1+$id.InternalId)),$id.InternalId))}
        }
    }
    function RegisterObjects($a) {
        foreach($o in $a.Objects){
            if($o.GetInstanceGuid().IsExported){$reg.Add((Ref $a $o))}
        }
    }
    function AddExport($a,$o,$uid){
        $a.AddRootObject($o)
        $o.SetInstanceGuid([FrostySdk.Ebx.AssetClassGuid]::new((Uid $uid),$o.GetInstanceGuid().InternalId))
    }
    $script:serial=0
    function Node($kind,$props=@{},$export=$false){
        $o=New-Object ('FrostySdk.Ebx.'+$kind)
        $script:serial++
        $o.Flags=[uint32](1381591000+$script:serial)
        foreach($k in $props.Keys){$o.$k=$props[$k]}
        if($export){AddExport $mode $o (5000+$script:serial)}
        else{$o.SetInstanceGuid([FrostySdk.Ebx.AssetClassGuid]::new([int]-1));$mode.AddObject($o,$false)}
        $r.Objects.Add((IP $o))
        $o
    }
    function Wire($src,$eventId,$dst,$inputId,$targetType='EventConnectionTargetType_Server'){
        $c=[FrostySdk.Ebx.EventConnection]::new()
        $c.Source=IP $src; $c.Target=IP $dst; $c.SourceEvent.Id=Port $eventId; $c.TargetEvent.Id=Port $inputId
        $c.TargetType=$targetType; $r.EventConnections.Add($c)
    }
    function Prop($src,$outId,$dst,$inId,$bits=3){
        $c=[FrostySdk.Ebx.PropertyConnection]::new()
        $c.Source=IP $src; $c.Target=IP $dst; $c.SourceFieldId=Port $outId; $c.TargetFieldId=Port $inId
        $c.Flags=$bits; $r.PropertyConnections.Add($c)
    }
    function Connect($root,$src,$outId,$dst,$inId){
        $c=[FrostySdk.Ebx.LinkConnection]::new()
        $c.Source=$src;$c.Target=$dst;$c.SourceFieldId=Port $outId;$c.TargetFieldId=Port $inId
        $root.LinkConnections.Add($c)
    }
    function ClockNode($seconds){
        Node DelayEntityData @{Delay=[single]$seconds; Realm='Realm_Server'; TimeDeltaType='TimeDeltaType_World';RunOnce=$false;AutoStart=$false;RemoveDuplicateEvents=$true}
    }
    function GateNode($open){Node EventGateEntityData @{Realm='Realm_Server';Default=$open}}
    function CompareNode($limit){Node CompareIntEntityData @{Realm='Realm_Server';A=0;B=$limit;TriggerOnStart=$false;TriggerOnPropertyChange=$false}}
    function OnRound($dst,$ev){Wire $start RoundStarted $dst $ev}
    function AttachAbility($a) {
        $name=([string]$a.RootObject.Name).ToLowerInvariant()
        $added=$am.AddEbx($name,$a,$bundle)
        Require ($added.IsAdded -and $added.AddedBundles.Count -eq 1) $name
        "Add $name"
    }

    Relocate $mode "$dir/fieldlab_sinai" 1000
    Relocate $bounds "$dir/fieldlab_boundary" 2000
    foreach($trigger in (Obj $bounds CombatAreaTriggerEntityData)){
        $trigger.IsAiAllowedOutside=$false
        $trigger.TimeToReturn=18
        $trigger.TimeToReturnInSurroundingAreaVehicle=18
    }
    # Keep the native combat area logic with the new map outline. The new prefab is instantiated once per inner ring.
    $modeRef.Blueprint=Ref $mode $r

    # The conquest perimeter includes the two HQ sectors. Remove shared interior edges.
    $cq='levels/mp/mp_desert/conquest0'
    $center=Asset "$cq/layer0_conquest0_layer"
    $mid=Obj $center VolumeVectorShapeData|Where-Object {$_.Points.Count -eq 51}
    $west=Obj (Asset "$cq/layer2_conquest0_team1") VolumeVectorShapeData
    $east=Obj (Asset "$cq/layer3_conquest0_team2") VolumeVectorShapeData
    $outer=Obj $layer VolumeVectorShapeData|Where-Object {$_.Points.Count -eq 25}
    Require ($mid.Points.Count -eq 51 -and $west.Points.Count -eq 17 -and $east.Points.Count -eq 13 -and $outer.IsClosed) 'full boundary'
    function SamePoint($a,$b){[Math]::Abs($a.x-$b.x) -lt 0.1 -and [Math]::Abs($a.z-$b.z) -lt 0.1}
    Require ((SamePoint $mid.Points[9] $west.Points[8]) -and (SamePoint $mid.Points[17] $west.Points[0]) -and (SamePoint $mid.Points[47] $east.Points[0]) -and (SamePoint $mid.Points[0] $east.Points[4])) 'headquarters seams'
    $outer.Points.Clear()
    foreach($n in 0..9){$outer.Points.Add($mid.Points[$n])}
    foreach($n in 9..16){$outer.Points.Add($west.Points[$n])}
    foreach($n in 17..47){$outer.Points.Add($mid.Points[$n])}
    foreach($n in 12..5){$outer.Points.Add($east.Points[$n])}
    Require ($outer.Points.Count -eq 57) 'perimeter count'
    $oldZones=@($linkLayer.LinkConnections|Where-Object {$_.SourceFieldId -in @((Port '0xf8f067fa'),(Port '0x58b20c44'),(Port '0x99db6947'))})
    Require ($oldZones.Count -eq 8) 'original team zones'
    $plan=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Locations.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    # Each sector has eight candidates. Do not favor the two original TDM team assembly areas.
    foreach($link in $oldZones){[void]$linkLayer.LinkConnections.Remove($link)}
    $sectors=@(Obj $layer VolumeVectorShapeData|Where-Object {$_.Points.Count -ne 57})
    Require ($sectors.Count -eq 4 -and $plan.zones.Count -eq 16) 'sector count'
    for($i=0;$i -lt $plan.zones.Count;$i++){
        if($i -lt 4){$z=$sectors[$i];$z.Points.Clear()}
        else{$z=[FrostySdk.Ebx.VolumeVectorShapeData]::new(); $z.Flags=100663296; AddExport $layer $z (3300+$i)}
        $z.IsClosed=$true;$z.Height=0;$z.Tension=0
        $x0,$z0,$x1,$z1=$plan.zones[$i]
        foreach($coord in @(@($x0,$z0),@($x0,$z1),@($x1,$z1),@($x1,$z0))){
            $v=[FrostySdk.Ebx.Vec3]::new();$v.x=[single]$coord[0];$v.y=165;$v.z=[single]$coord[1];$z.Points.Add($v)
        }
        Connect $linkLayer (Ref $layer $modeRef) '0xf8f067fa' (Ref $layer $z) '0x00000000'
    }
    foreach($pin in '0x58b20c44','0x99db6947'){Connect $linkLayer (Ref $layer $modeRef) $pin (Ref $layer $outer) '0x00000000'}
    $weights=$table[39]
    $weights.InitialZoneRandomized=$true
    $weights.FriendlyWeight=-72;$weights.FriendlyWeightCap=8
    $weights.EnemyWeight=-72
    $weights.RecentSpawnDuration=[single]1.2;$weights.RecentSpawnWeight=-450
    foreach($spt in (Obj $mode CharacterSpawnReferenceObjectData)){
        $spt.SpawnProtectionRadius=12
        $spt.TryToSpawnOutOfSight=$false
    }
    $sources=@{}
    function Position($rec){
        $path=[string]$rec[0]
        Require ($path.StartsWith('levels/mp/mp_desert/')) 'Sinai position source'
        if(!$sources.ContainsKey($path)){$sources[$path]=@(Obj (Asset $path) AlternateSpawnEntityData)}
        $pt=$sources[$path][[int]$rec[1]]
        $t=$pt.Transform.trans
        Require ($pt.Enabled -and [Math]::Abs($t.x-$rec[2]) -lt 0.03 -and [Math]::Abs($t.y-$rec[3]) -lt 0.03 -and [Math]::Abs($t.z-$rec[4]) -lt 0.03) 'ground point'
        $pt.Transform
    }
    $orig=@(Obj $layer AlternateSpawnEntityData)
    Require ($orig.Count -eq 77 -and $plan.births.Count -eq 128) 'old spawns'
    for($i=0;$i -lt $plan.births.Count;$i++){
        if($i -lt $orig.Count){$where=$orig[$i]}
        else{
            $where=[FrostySdk.Ebx.AlternateSpawnEntityData]::new()
            $where.Flags=100663296; AddExport $layer $where (3500+$i)
            foreach($port in '0xac471191','0xcae4eb12'){Connect $linkLayer (Ref $layer $modeRef) $port (Ref $layer $where) '0x00000000'}
        }
        $where.Team='TeamNeutral';$where.Priority=10;$where.UseAsFallback=$false;$where.Enabled=$true
        $where.Transform=Position $plan.births[$i]
    }
    # Reserve the sidearm slot. Clear every preselected weapon and gadget on player spawn.
    $pistol=Asset 'gameplay/weapons/sidearms/coltm1911/u_m1911'
    $side=(Asset 'gameplay/characters/soldiers/simplesoldierspawncustomization').RootObject.Weapons[1]
    Require ($side.Weapon.External.FileGuid -eq $pistol.FileGuid -and $side.Slot.ToString() -eq 'WeaponSlot_1') 'M1911'
    $kit=Asset 'gameplay/weapons/fieldkits/sentry'
    Relocate $kit "$dir/fieldlab_sidearm" 4000
    $def=$kit.RootObject
    $def.Weapons.Clear()
    $def.Weapons.Add($side)
    $def.ActiveSlot='WeaponSlot_1'
    $def.KeepCurrentActiveSlot=$false
    $def.ClearVisualState=$false
    $def.RemoveAllExistingWeapons=$true
    $def.DisableDeathPickup=$false
    $def.DeathPickup=([FrostySdk.Ebx.CustomizeSoldierData]::new()).DeathPickup
    $def.OverrideMaxHealth=-1;$def.OverrideCriticalHealthThreshold=-1
    $def.Unlocks.Clear();$def.VisualGroups.Clear()
    [void]$kit.AddDependency($pistol.FileGuid)
    foreach($dep in $side.UnlockAssets){if($dep.Type.ToString() -eq 'External'){[void]$kit.AddDependency($dep.External.FileGuid)}}
    [void]$mode.AddDependency($kit.FileGuid)
    $equip=Node BFCustomizeSoldierEntityData @{Realm='Realm_Server';CustomizeSoldierData=(Ref $kit $def);AutoPreloadOnCreation=$true}
    $core=$table[6]
    Require ($core.Blueprint.External.FileGuid.ToString() -eq '39cf7db9-9dfd-47e4-8352-6cd9712937ef') 'core'
    # Apply from a live player event after kit initialization, not via the raw spawn event.

    # Pickups are real weapon entities in the Sinai world layer, not grants on a timer.
    $items=@(
        @('smg_mp18trench_blitzzep','smg/mp18/u_mp18_wep_trench',96),
        @('shot_remingtonsweep','shotguns/remingtonm10/u_remingtonm10_wep_sweeper',24),
        @('lmg_madsenmg','lmg/madsenmg/u_madsenmg_wep_stability',90),
        @('semi_mondragon','semiauto/mondragon/u_mondragon_wep_bipod',50),
        @('bolt_gewehr98long','singleaction/gewehr98/u_gewehr98_wep_longrange',30),
        @('smg_beretta1918_bayonet','smg/berettam1918/u_berettam1918_wep_trench',100),
        @('shot_browninga5','shotguns/browninga5/u_browninga5_wep_extensiontube',32),
        @('lmg_huotautorifle','lmg/huotautorifle/u_huotautorifle_wep_range',100)
    )
    $lootDefs=@()
    foreach($item in $items){
        $assetName='gameplay/weapons/'+$item[1]
        $gun=Asset $assetName
        $src=Obj (Asset ('gameplay/sp/pickups/sp_pickup_wep'+$item[0])) WeaponUnlockPickupEntityData
        $spec=$src.Weapons[0]
        Require ($spec.UnlockWeaponAndSlot.Weapon.External.FileGuid -eq $gun.FileGuid -and $spec.UnlockWeaponAndSlot.Weapon.External.ClassGuid -eq $gun.RootInstanceGuid) $assetName
        $bundles=@($am.GetEbxEntry($assetName).EnumerateBundles()|ForEach-Object {$am.GetBundleEntry($_).Name})
        Require ($bundles -contains 'win32/gameplay/weapons/bundling/weaponsbundlecommon') 'map safe weapon'
        $spec.UnlockWeaponAndSlot.Slot='WeaponSlot_0'
        $spec.AltWeaponSlot=-1;$spec.LinkedToWeaponSlot=-1
        $spec.MinAmmo=$item[2];$spec.MaxAmmo=$item[2]
        $lootDefs+=$spec
        [void]$layer.AddDependency($gun.FileGuid)
        foreach($dep in $spec.UnlockWeaponAndSlot.UnlockAssets){if($dep.Type.ToString() -eq 'External'){[void]$layer.AddDependency($dep.External.FileGuid)}}
    }
    $physics=Asset 'gameplay/pickups/droppedkitphysics'
    [void]$layer.AddDependency($physics.FileGuid)
    $lootEntities=@()
    for($i=0;$i -lt $plan.weapons.Count;$i++){
        $box=[FrostySdk.Ebx.WeaponUnlockPickupEntityData]::new()
        $box.Flags=[uint32](432180000+$i)
        $box.Weapons.Add($lootDefs[($i*5+3)%8])
        $box.PhysicsBlueprint=Ref $physics $physics.RootObject
        $box.PreferredWeaponSlot=0;$box.IconName='pickups.weapon'
        $box.UseForPersistence=$false;$box.AllowPickup=$true;$box.UseWeaponMesh=$true
        $box.InteractionRadius=[single]2.6;$box.DisplayWithinRadius=45;$box.TacticalRadius=75
        $box.RandomizeAmmoOnDropForPlayer='PickupPlayerEnum_AIOnly'
        $box.DisplayInMiniMap=$true;$box.UseDisplayWithinRadius=$true
        $box.PositionIsStatic=$true;$box.ContentIsStatic=$true
        $box.IgnoreNullWeaponSlots=$false;$box.ForceWeaponSlotSelection=$true;$box.UnspawnOnPickup=$true
        $box.ReplaceAllContent=$false;$box.HasAutomaticAmmoPickup=$false
        $box.UnspawnOnAmmoPickup=$false;$box.KeepAmmoState=$true
        $box.RemoveWeaponOnDrop=$false;$box.IsTraversable=$true;$box.IsCharacterCollidable=$true
        $box.Enabled=$true
        $loc=Position $plan.weapons[$i]
        $box.Transform=$loc
        $box.Transform.trans.y=[single]($loc.trans.y+0.27)
        AddExport $layer $box (6000+$i)
        $layer.RootObject.Objects.Add((IP $box))
        $lootEntities+=$box
    }
    Require ($lootEntities.Count -eq 96) 'ground loot'

    Require ($table[26].EnableSquads -and $table[39].InitialZoneRandomized) 'squads and scatter'
    $table[26].AutoBalance=$false
    $deploy=Node BoolEntityData @{Realm='Realm_Server';DefaultValue=$true}
    $deployNet=Node SyncedBoolEntityData @{} $true
    OnRound $deploy SetTrue
    Prop $deploy Value $deployNet In
    foreach($point in (Obj $mode CharacterSpawnReferenceObjectData)){
        Prop $deployNet Out $point Enabled 1
    }
    # Scorekeepers and the stock finish sequence stay in the map. Replace the win inputs, not the end-of-round UI.
    $ties=@($r.EventConnections|Where-Object {$_.Source.Internal -eq $table[34] -and $_.SourceEvent.Id -eq (Port Out)})
    Require ($ties.Count -ge 10) 'native draw path'
    foreach($edge in @($r.EventConnections)){
        if(($edge.Target.Internal -eq $finishGate -and $edge.TargetEvent.Id -eq (Port In)) -or
          ($edge.Source.Internal -eq $finish -and $edge.SourceEvent.Id -eq (Port 'A=B'))){
            [void]$r.EventConnections.Remove($edge)
        }
    }
    foreach($edge in $ties){
        Wire $finish 'A=B' $edge.Target.Internal ('0x{0:x8}' -f $edge.TargetEvent.Id) $edge.TargetType
    }
    # The tally is sampled in two phases. Counters reset, then each living human or bot generates one Player event.
    $sampling=GateNode $true
    $waiting=GateNode $true
    $live=GateNode $false
    # Bound an unarmed round if one of the bot teams never deploys.
    $failsafe=ClockNode 120
    OnRound $failsafe In
    Wire $waiting Out $failsafe Reset
    Wire $failsafe Out $finishGate In
    $first=ClockNode 6
    $collect=ClockNode 0.15
    $decide=ClockNode 0.35
    $again=ClockNode 1.5
    $confirm=ClockNode 0.4
    $hardStop=ClockNode 116.9
    $teardown=Node EventSplitterEntityData @{Realm='Realm_Server';RunOnce=$false}
    OnRound $sampling Open
    OnRound $waiting Open
    OnRound $live Close
    OnRound $first In
    Wire $first Out $sampling In
    Wire $sampling Out $collect In
    Wire $collect Out $decide In
    Wire $decide Out $again In
    Wire $again Out $sampling In
    $both1=CompareNode 0; $both2=CompareNode 0
    $empty1=CompareNode 0; $empty2=CompareNode 0
    $counters=@{}
    foreach($team in 1,2) {
        $iter=Node PlayerIteratorEntityData @{Realm='Realm_Server';Team="Team$team";PlayerType='PlayerTypeEnum_All';Alive=$true;RandomizeFromStart=$false}
        $counter=Node IntEntityData @{Realm='Realm_Server';DefaultValue=0;IncDecValue=1}
        $counters[$team]=$counter
        Wire $sampling Out $counter Reset
        Wire $collect Out $iter '0x0c51e7bf'
        Wire $iter Player $counter Increment
        if($team -eq 1){Prop $counter Value $both1 A;Prop $counter Value $empty1 A}
        else{Prop $counter Value $both2 A;Prop $counter Value $empty2 A}
    }
    foreach($prop in $r.PropertyConnections){
        $from=$prop.Source.Internal; $to=$prop.Target.Internal
        if(($from -eq $table[9] -or $from -eq $table[14]) -and $prop.SourceFieldId -eq (Port Kills) -and
            ($to -eq $finish -or $to -eq $table[10] -or $to -eq $table[11] -or $to -eq $table[23])){
            $i=if($from -eq $table[9]){1}else{2}
            $prop.Source=IP $counters[$i]; $prop.SourceFieldId=Port Value
        }
    }
    Wire $decide Out $both1 In
    Wire $both1 'A>B' $both2 In
    # Avoid closing the deployment screen while the offline player is still selecting a kit.
    # Fall back to native two-team readiness if an MSK build does not expose a human type.
    $canStart=GateNode $false
    $lateStart=ClockNode 24
    OnRound $canStart Close
    OnRound $lateStart In
    Wire $lateStart Out $canStart Open
    Wire $both2 'A>B' $canStart In
    Wire $canStart Out $waiting In
    Wire $waiting Out $lateStart Reset
    Wire $teardown '0xf7ce107f' $lateStart Reset
    Wire $both2 'A>B' $confirm Reset
    Wire $waiting Out $waiting Close
    Wire $waiting Out $deploy SetFalse
    Wire $waiting Out $live Open
    OnRound $hardStop In
    Wire $decide Out $live In
    Wire $live Out $empty1 In
    Wire $empty1 'A>B' $empty2 In
    # Latch the first wipe only. No revival window.
    $graceGate=GateNode $true
    OnRound $graceGate Open
    Wire $both2 'A>B' $graceGate Open
    Wire $empty1 'A=B' $graceGate In
    Wire $empty2 'A=B' $graceGate In
    Wire $graceGate Out $graceGate Close
    Wire $graceGate Out $confirm In
    Wire $confirm Out $finishGate In
    Wire $hardStop Out $finishGate In
    Wire $finishGate Out $teardown '0x66b8ed9e'
    foreach($gate in @($sampling,$live,$waiting)){Wire $teardown '0xf7ce107f' $gate Close}
    foreach($timer in @($failsafe,$first,$collect,$decide,$again,$confirm,$hardStop)){Wire $teardown '0xf7ce107f' $timer Reset}

    # PlayerDied carries the player reference. Validate identity before selecting the losing team.
    $isHuman=Node ComparePlayerEntityData @{Realm='Realm_Server'}
    $humanEnd=GateNode $true
    OnRound $humanEnd Open
    OnRound $isHuman Reset
    # Loop a delayed live-player check until the local human has a soldier. Stop after the first success.
    # Separate Teams 1 and 2 use the same iterator semantics as native BF1 modes.
    $humanPoll=ClockNode 0.65
    $looking=GateNode $true
    $dressed=GateNode $true
    OnRound $looking Open
    OnRound $dressed Open
    OnRound $humanPoll In
    Wire $core OnPlayerSpawned $looking In
    Wire $humanPoll Out $looking In
    Wire $looking Out $humanPoll In
    foreach($team in 1,2){
        $scan=Node PlayerIteratorEntityData @{Realm='Realm_Server';Team="Team$team";PlayerType='PlayerTypeEnum_HumanOnly';Alive=$true;RandomizeFromStart=$false}
        Wire $humanPoll Out $scan '0x0c51e7bf'
        Wire $scan Player $dressed In
    }
    # Stock core passes the player-filtered spawn event through this server output.
    Wire $core '0xc3329e1e' $dressed In
    Wire $dressed Out $isHuman '0x51a9e849'
    Wire $dressed Out $canStart Open
    Wire $dressed Out $equip Apply
    Wire $dressed Out $dressed Close
    Wire $dressed Out $looking Close
    Wire $dressed Out $humanPoll Reset
    Wire $teardown '0xf7ce107f' $looking Close
    Wire $teardown '0xf7ce107f' $dressed Close
    Wire $teardown '0xf7ce107f' $humanPoll Reset
    Wire $core PlayerDied $isHuman ComparePlayer
    Wire $isHuman Match $humanEnd In
    Wire $teardown '0xf7ce107f' $humanEnd Close
    Wire $teardown '0xf7ce107f' $finishGate Close
    # Send the stock Team 2 win sequence for a Team 1 human loss and vice versa.
    foreach($team in 1,2){
        $teamFilter=Node TeamFilterEntityData @{Realm='Realm_Server';Team="Team$team";InvertFilter=$false;GenerateEventForEveryMatchingTeamMember=$false;GetTeamFromPlayerEvent=$false;ForwardToSpectators=$false}
        Wire $humanEnd Out $teamFilter In
        $outcome=if($team -eq 1){'A<B'}else{'A>B'}
        $branch=@($r.EventConnections|Where-Object {$_.Source.Internal -eq $finish -and $_.SourceEvent.Id -eq (Port $outcome)})
        Require ($branch.Count -ge 10) 'stock win wiring'
        foreach($c in $branch){Wire $teamFilter '0xd647e388' $c.Target.Internal ('0x{0:x8}' -f $c.TargetEvent.Id) $c.TargetType}
        Wire $teamFilter '0xd647e388' $teardown '0x66b8ed9e'
    }
    # Seal both ordinary deployment points on the first death, including during assembly.
    $death=Node StatEventListenerEntityData @{StatEvent='StatEvent_Death';Enabled=$true;FilterUsesPlayer2=$false}
    Wire $death '0x736825ba' $deploy SetFalse
    Wire $core PlayerDied $deploy SetFalse
    foreach($spawn in (Obj $mode CharacterSpawnReferenceObjectData)){
        Require $spawn.OnlySendEventForHumanPlayers "original human spawn events"
        $spawn.MaxCount=40
    }
    # The TDM layer stores the original map outline in world coordinates. The five nested rings use that same space.
    # Direct timers never depend on player filtering or on census counts.
    $rings=$plan.rings
    $off1='0xbf943d23';$off2='0xbf943d20';$on1='0xb3a43636';$on2='0xb3a43635'
    $previous=$initial
    OnRound $initial $on1
    OnRound $initial $on2
    # In MSK the native spawn event may arrive without RoundStarted. Accept the first event only.
    $race=GateNode $true
    OnRound $race In
    Wire $core OnPlayerSpawned $race In
    Wire $race Out $race Close
    Wire $teardown '0xf7ce107f' $race Close
    $clocks=@()
    foreach($defRow in $rings){
        $timer=ClockNode $defRow[0]
        Wire $race Out $timer In
        Wire $teardown '0xf7ce107f' $timer Reset
        $clocks+=$timer
    }
    $red=Asset 'fx/weapons/grenades/fx_handflare_red'
    $green=Asset 'fx/weapons/grenades/fx_signal_green'
    foreach($color in @($red,$green)){
        $bNames=@($am.GetEbxEntry(([string]$color.RootObject.Name).ToLowerInvariant()).EnumerateBundles()|ForEach-Object {$am.GetBundleEntry($_).Name})
        Require ($bNames -contains 'win32/gameplay/weapons/bundling/weaponsbundlecommon') 'shared FX'
        [void]$mode.AddDependency($color.FileGuid)
    }
    $origin=$modeRef.BlueprintTransform.trans
    Require ([Math]::Abs($modeRef.BlueprintTransform.right.x-1) -lt 0.001 -and [Math]::Abs($modeRef.BlueprintTransform.up.y-1) -lt 0.001 -and [Math]::Abs($modeRef.BlueprintTransform.forward.z-1) -lt 0.001) 'map transform'
    function Signal($fx,$wx,$wy,$wz,$go,$stop){
        $beacon=Node EffectReferenceObjectData @{Blueprint=(Ref $fx $fx.RootObject);LocalPlayerId='LocalPlayerId_Invalid';AutoStart=$false;LightmapResolutionScale=[single]1}
        $mat=$beacon.BlueprintTransform
        $tr=$mat.trans
        $tr.x=[single]($wx-$origin.x);$tr.y=[single]($wy-$origin.y);$tr.z=[single]($wz-$origin.z)
        $mat.trans=$tr
        $beacon.BlueprintTransform=$mat
        Wire $go '0xf7ce107f' $beacon Start 'EventConnectionTargetType_Client'
        Wire $stop '0xf7ce107f' $beacon Stop 'EventConnectionTargetType_Client'
    }
    # Only two small network events are needed per cue. Each client fans out to the local FX.
    function SignalGroup($begin,$end){
        $show=Node EventSplitterEntityData @{Realm='Realm_Client';RunOnce=$false}
        $hide=Node EventSplitterEntityData @{Realm='Realm_Client';RunOnce=$false}
        $pulse=ClockNode 4.5
        $relay=Node EventSplitterEntityData @{Realm='Realm_Server';RunOnce=$false}
        Wire $begin Out $relay '0x66b8ed9e'
        Wire $relay '0xf7ce107f' $show '0x66b8ed9e' 'EventConnectionTargetType_NetworkedClient'
        Wire $relay '0xf7ce107f' $pulse In
        Wire $pulse Out $relay '0x66b8ed9e'
        if($null -ne $end){
            Wire $end Out $pulse Reset
            Wire $end Out $hide '0x66b8ed9e' 'EventConnectionTargetType_NetworkedClient'
        }
        Wire $teardown '0xf7ce107f' $pulse Reset
        Wire $teardown '0xf7ce107f' $hide '0x66b8ed9e' 'EventConnectionTargetType_NetworkedClient'
        $show;$hide
    }
    for($i=0;$i -lt $rings.Count;$i++){
        $at,$cx,$cz,$radius=$rings[$i]
        $switchAt=$clocks[$i]
        $shape=New-Object FrostySdk.Ebx.VolumeVectorShapeData
        $shape.Height=0; $shape.Flags=100663296; $shape.IsClosed=$true; $shape.Tension=0
        for($j=0;$j -lt 48;$j++){
            $phi=-2*[math]::PI*$j/48
            $pt=New-Object FrostySdk.Ebx.Vec3
            $pt.x=[single]($cx+$radius*[Math]::Cos($phi));$pt.y=165
            $pt.z=[single]($cz+$radius*[Math]::Sin($phi))
            $shape.Points.Add($pt)
        }
        AddExport $layer $shape (3000+$i)
        $inner=Node LogicPrefabReferenceObjectData @{Blueprint=(Ref $bounds $bounds.RootObject);Flags=[uint32](1889789201+$i);SubRealm='SubRealm_All';LocalPlayerId='LocalPlayerId_Invalid'} $true
        $portName="FieldLabCircle$i"
        $slot=[FrostySdk.Ebx.DynamicLink]::new()
        $slot.Id=Port $portName
        $interface.OutputLinks.Add($slot)
        foreach($k in '0xb2f58097','0xb2f58094'){
            Connect $r (IP $inner) $k (IP $interface) $portName
        }
        Connect $linkLayer (Ref $layer $modeRef) $portName (Ref $layer $shape) '0x00000000'
        OnRound $inner $off1;OnRound $inner $off2
        Wire $switchAt Out $previous $off1;Wire $switchAt Out $previous $off2
        Wire $switchAt Out $inner $on1;Wire $switchAt Out $inner $on2
        $end=if($i -lt 4){$clocks[$i+1]}else{$null}
        $begin=if($i -eq 0){$race}else{$clocks[$i-1]}
        $cueEnd=if($i -lt 4){$switchAt}else{$null}
        $hi=$plan.heights[$i]
        $gg,$gh=SignalGroup $begin $cueEnd
        foreach($h in @(0,12,25)){Signal $green $cx ($hi.center+$h) $cz $gg $gh}
        $rg,$rh=SignalGroup $switchAt $end
        for($j=0;$j -lt $hi.edge.Count;$j++){
            $pt=$shape.Points[[int](48*$j/$hi.edge.Count)]
            Signal $red $pt.x $hi.edge[$j] $pt.z $rg $rh
        }
        $previous=$inner
    }
    # Refresh the map's local registry references only. Other levels retain their original assets.
    $oldCount=$reg.Count
    for($idx=$reg.Count-1;$idx -ge 0;$idx--){
        if($reg[$idx].External.FileGuid -eq $oldMode){$reg.RemoveAt($idx)}
    }
    Require ($oldCount-$reg.Count -eq 15) 'TDM registry'
    RegisterObjects $mode
    RegisterObjects $bounds
    foreach($w in $lootEntities){$reg.Add((Ref $layer $w))}
    [void]$registry.AddDependency($layer.FileGuid)
    Require ($reg.Count -eq 184) 'export count'
    [void]$mode.AddDependency($bounds.FileGuid)
    [void]$registry.AddDependency($mode.FileGuid)
    [void]$registry.AddDependency($bounds.FileGuid)
    [void]$layer.AddDependency($mode.FileGuid)
    "Sinai round graph -- entities $($r.Objects.Count), events $($r.EventConnections.Count), properties $($r.PropertyConnections.Count), links $($r.LinkConnections.Count)"
    AttachAbility $kit
    AttachAbility $bounds
    AttachAbility $mode
    Save-Asset $registry
    $layerPath="$dir/layer0_teamdeathmatch0_layer"
    $am.ModifyEbx($layerPath,$layer)
    "Edit $layerPath"
    Save-Asset $map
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