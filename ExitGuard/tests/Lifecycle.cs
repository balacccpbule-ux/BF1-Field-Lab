using System;
using System.IO;
using System.Threading;
using System.Diagnostics;
using System.Diagnostics.Eventing.Reader;
class Lifecycle {
    static void Check(bool ok,string name){if(!ok)throw new Exception(name); Console.WriteLine("PASS "+name);}
    static int Main(){
        string folder=AppDomain.CurrentDomain.BaseDirectory;
        string client=Path.Combine(folder,"Fixture.exe"), stats=Path.Combine(folder,"sample.bin"),meta=Path.Combine(folder,"sample.xml");
        var psi=new ProcessStartInfo(client){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=folder};
        using(var task=Process.Start(psi))using(var unrelated=Process.Start(psi)){
            try{
                long birth=task.StartTime.ToUniversalTime().ToFileTimeUtc();
                var watch=new Instance(task,client);
                var bad=new Instance(task,client+".other");
                var keys=new ExitPolicy();
                File.WriteAllText(stats,"test-state");File.WriteAllText(meta,"<sample/>");
                var saves=new Saves(stats,meta,birth);
                Check(saves.Paired(),"two correlated writes");
                File.SetLastWriteTimeUtc(meta,DateTime.UtcNow.AddMinutes(-10));
                Check(!saves.Paired(),"unrelated writes rejected");
                Check(!bad.StopIfSafe(saves) && !task.HasExited,"different path cannot terminate");
                Check(!watch.StopIfSafe(saves)&&!task.HasExited,"fresh save delays cleanup");
                Thread.Sleep(3350);
                using(var writer=new FileStream(stats,FileMode.Open,FileAccess.ReadWrite,FileShare.Read)){
                    Check(!watch.StopIfSafe(saves)&&!task.HasExited,"live save write veto");
                }
                Check(!bad.StopIfSafe(saves)&&!task.HasExited,"wrong path rejected after quiet period");
                keys.Request(0);
                Check(keys.ShouldStop(9,UI.Stalled,9,4,false)&&watch.StopIfSafe(saves)&&task.WaitForExit(2500),"stuck test client exits");
                Check(!unrelated.HasExited, "second instance of identical test client stays alive");
                Check(!watch.StopIfSafe(saves),"do not act twice on old PID");
                Check(File.ReadAllText(stats)=="test-state","no game data edits");
            } finally {if(!task.HasExited)task.Kill();if(!unrelated.HasExited)unrelated.Kill();task.WaitForExit(2000);unrelated.WaitForExit(2000);}
        }
        using(var reader=new EventLogReader(new EventLogQuery("Application",PathType.LogName,CrashReports.Filter){ReverseDirection=true})){
            int checkedRows=0; EventRecord r;
            while((r=reader.ReadEvent())!=null){using(r){
                if(r.Properties.Count<11 || !String.Equals((string)r.Properties[10].Value,Launcher.Game,StringComparison.OrdinalIgnoreCase))continue;
                int id=Convert.ToInt32(r.Properties[8].Value);
                long at=Convert.ToInt64(r.Properties[9].Value);
                if(!CrashReports.Match(r,id,at,Launcher.Game))throw new Exception("failed historical match");
                if(CrashReports.Match(r,id+1,at,Launcher.Game)||CrashReports.Match(r,id,at+1,Launcher.Game)||CrashReports.Match(r,id,at,client))throw new Exception("cross-match");
                checkedRows++;
            }}
            Console.WriteLine("Application error replay: "+checkedRows+" reports");
        }
        Check(Launcher.Valid(new[]{"-dataPath","./ModData/EmperorV2-P2"}),"Volume 2 accepted");
        Check(Launcher.Valid(new[]{"-dataPath","./ModData/EmperorV2-P3"}),"Volume 2 spread accepted");
        Check(Launcher.Valid(new[]{"-dataPath","./ModData/EmperorV3"}),"EmperorV3 accepted");
        Check(Launcher.Valid(new[]{"-dataPath","./ModData/EmperorV2"}),"Volume 1 accepted");
        Check(!Launcher.Valid(new[]{"-dataPath","../ModData/EmperorV2"})&&!Launcher.Valid(new[]{"-dataPath","./ModData/EmperorV2","extra"}),"unknown arguments rejected");
        return 0;
    }
}