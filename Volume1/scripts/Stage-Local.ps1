[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
try{
$ErrorActionPreference='Stop'; $sdk=(Join-Path $env:LOCALAPPDATA "BF1Emperor\OfflineModCheck-20261217\AuditFieldBefore"); Set-Location -LiteralPath $sdk;[Environment]::CurrentDirectory=$sdk; foreach($f in @('ThirdParty/Newtonsoft.Json.dll','FrostyHash.dll','FrostySdk.dll','Profiles/BF1SDK.dll','FrostyCore.dll','FrostyModSupport.dll','FrostyModManager.exe')){[void][Reflection.Assembly]::LoadFrom((Join-Path $sdk $f))};[FrostySdk.ProfilesLibrary]::Initialize([FrostySdk.Profile[]]@());[FrostySdk.ProfilesLibrary]::Initialize('bf1'); Add-Type -TypeDefinition 'using System;using System.Reflection;public class BfResolve{public static void Set(Assembly bf){AppDomain.CurrentDomain.AssemblyResolve+=(s,a)=>a.Name.Split((char)44)[0]=="EbxClasses"?bf:null;}}'; [BfResolve]::Set([Reflection.Assembly]::LoadFrom((Join-Path $sdk 'Profiles/BF1SDK.dll')));[FrostySdk.TypeLibrary]::Initialize($true); $game='Q:\BF1Launcher\MSK-5161504\ModData\EmperorV2';$fs=[FrostySdk.FileSystem]::new($game);foreach($s in [FrostySdk.ProfilesLibrary]::Sources){$fs.AddSource($s.Path,$s.SubDirs)}; $fs.Initialize($null);$rm=[FrostySdk.Managers.ResourceManager]::new($fs);$rm.Initialize(); $am=[FrostySdk.Managers.AssetManager]::new($fs,$rm);$am.Initialize($false,$null);
$package='K:\Project\BF1\BF1-Field-Lab\release'
$vanilla='Q:\SteamLibrary\steamapps\common\Battlefield 1'
$modOut='Q:\BF1Launcher\OneLifeArsenal\MSK04-FieldLabVerified'
$rel='../../../OneLifeArsenal/MSK04-FieldLabVerified'
if([IO.Path]::GetFullPath($fs.BasePath+$rel) -ne $modOut){throw 'bad path'}
if ($fs.Head -ne 1386013) {throw 'patch mismatch'}
Add-Type -ReferencedAssemblies (Join-Path $sdk 'FrostySdk.dll') -TypeDefinition '
using System;
using System.Runtime.InteropServices;
using FrostySdk.Interfaces;
public class ArmoryLog : ILogger {
 public void Log(string text,params object[] args) {}
 public void LogWarning(string text,params object[] args){Console.WriteLine("Warning "+text);}
 public void LogError(string text,params object[] args){throw new Exception(text);}
 [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
 [return: MarshalAs(UnmanagedType.U1)]
 static extern bool CreateSymbolicLink(string link, string original, int flags);
 public static void Link(string dest,string src,int folder) {
  if(!CreateSymbolicLink(dest,src,folder | 2))throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  if(!(folder==1?System.IO.Directory.Exists(dest):System.IO.File.Exists(dest)))throw new System.IO.IOException(dest);
 }
}'
[Frosty.Core.App]::Logger=[ArmoryLog]::new()
[IO.File]::WriteAllText((Join-Path $sdk 'offline-check.json'),'{}')
[Frosty.Core.Config]::Load((Join-Path $sdk 'offline-check.json'))
$ex=[Frosty.ModSupport.FrostyModExecutor]::new()
$ex.Logger=[Frosty.Core.App]::Logger
$type=$ex.GetType()
$priv=[Reflection.BindingFlags]'Instance,NonPublic'
foreach($v in @('fs','rm','am')){$type.GetField($v,$priv).SetValue($ex,(Get-Variable -Name $v -ValueOnly))}
$type.GetField('modDirName',$priv).SetValue($ex,$rel)
foreach($file in (Get-ChildItem -LiteralPath $package -Filter '*.fbmod')){
 $mod=[Frosty.Core.Mod.FrostyMod]::new($file.FullName)
 "Load "+$file.Name
 if(!$mod.NewFormat){throw 'wrong mod format'}
 $type.GetMethod('ProcessModResources',$priv).Invoke($ex,@($mod))
}
$mods=$type.GetField('modifiedEbx',$priv).GetValue($ex)
$mods.Keys
if($mods.Count -ne 16 -or ($mods.Keys -match '^(ai/|gameplay/kits/|gameconfigurations/)') -or ($mods.Keys -match '/winchesterm1907_gunsway$')){throw "Unexpected assets $($mods.Count)"}
$cas=$type.GetField('casData',$priv).GetValue($ex)
$bat=$type.GetNestedType('SuperBundleAction','NonPublic')
if(Test-Path -LiteralPath $modOut){throw 'needs new empty directory'}
function Copy-FieldSource([string]$source,[string]$dest) {
    $item=Get-Item -LiteralPath $source
    $path=$item.FullName
    if(!$path.StartsWith($game+'\',[StringComparison]::OrdinalIgnoreCase)){throw "Outside overlay $path"}
    $real=$vanilla+$path.Substring($game.Length)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        if(!(Test-Path -LiteralPath $real -PathType Leaf) -or ([string]$item.Target -ne $real)){throw "Unexpected link $path to $($item.Target), expected $real"}
        [ArmoryLog]::Link($dest,$real,0)
    } else {
        if($item.Length -gt 64MB){throw "Unexpected local resource $path"}
        [IO.File]::Copy($path,$dest)
    }
}
$patch=Join-Path $modOut 'Patch'
[void][IO.Directory]::CreateDirectory($patch)
[ArmoryLog]::Link("$modOut\Data","$vanilla\Data",1)
foreach($f in Get-ChildItem -LiteralPath "$game\Patch" -File -Recurse){
 $to=Join-Path $patch ($f.FullName.Substring($game.Length+7))
 [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
 if($f.Extension -eq '.cas'){ Copy-FieldSource $f.FullName $to }
 elseif($f.Extension -eq '.cat' -or $f.Name -eq 'initfs_Win32'){[IO.File]::Copy($f.FullName,$to)}
}
$fs.ResetManifest()
$ev=[Threading.ManualResetEvent]::new($false)
$total=0
foreach($sb in $fs.SuperBundles){
 if(!$fs.ResolvePath($sb+'.toc')){continue}
 $job=[Activator]::CreateInstance($bat,@([string]$sb,$ev,$ex,($rel+'/Patch'),[Threading.CancellationToken]::None))
 $job.Run()
 if($job.HasErrored){throw $job.Exception}
 foreach($ext in @('toc','sb')){
  $to=Join-Path $patch ($sb+'.'+$ext)
  if(!$job.($ext+'Modified')){
   $from=$fs.ResolvePath($sb+'.'+$ext)
   if(!$from -or !(Test-Path -LiteralPath $from)){throw ('missing '+$sb+' '+$ext)}
   [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
   Copy-FieldSource $from $to
  }
 }
 if($job.CasRefs.Count -gt 0){
  $catalog=$fs.GetCatalogFromSuperBundle($sb)
  "$sb $catalog assets=$($job.CasRefs.Count)"
  foreach($sha in $job.CasRefs){$cas.Add($catalog,$sha)}
 }
 $total++
}
"Bundles: $total"
foreach($entry in $cas.EnumerateEntries()){
 $dir=Join-Path $patch $entry.Catalog
 if(!(Test-Path -LiteralPath "$dir\cas.cat")){throw "missing catalog $dir"}
 "Writing $dir";$type.GetMethod('WriteArchiveData',$priv).Invoke($ex,@($dir.psobject.BaseObject,$entry.psobject.BaseObject))
}
$rd=[FrostySdk.IO.DbReader]::new([io.file]::OpenRead($fs.ResolvePath('layout.toc')),$fs.CreateDeobfuscator())
$layout=$rd.ReadDbObject();$rd.Dispose()
$wr=[FrostySdk.IO.DbWriter]::new([io.file]::Create("$patch\layout.toc"),$true,$false)
$wr.Write($layout);$wr.Dispose()
"Built $modOut"

} catch { $_.Exception.ToString();$_.InvocationInfo.PositionMessage; exit 1 }