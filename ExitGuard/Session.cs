using System;
using System.IO;
using System.Diagnostics;
using System.Diagnostics.Eventing.Reader;
using System.Threading;

static class Log {
    static readonly object gate=new object();
    internal static readonly string Folder=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Logs");
    public static void Line(string s){
        try{lock(gate){
            Directory.CreateDirectory(Folder);
            string path=Path.Combine(Folder,"guard.log");
            if(File.Exists(path) && new FileInfo(path).Length>1048576){
                File.Copy(path,path+".previous",true);
                File.WriteAllText(path,"");
            }
            File.AppendAllText(path,DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff")+" "+s+Environment.NewLine);
        }}catch(IOException){}catch(UnauthorizedAccessException){}
    }
}

sealed class Saves {
    readonly string stats, meta;
    readonly long birth;
    internal Saves(string statsFile,string metaFile,long start){stats=statsFile;meta=metaFile;birth=start;}
    static long Stamp(string file){return File.GetLastWriteTimeUtc(file).ToFileTimeUtc();}
    public bool Paired(){
        long a=Stamp(stats), b=Stamp(meta);
        return a>=birth && b>=birth && Math.Abs(a-b)<=TimeSpan.FromSeconds(4).Ticks;
    }
    public double Quiet(){
        long latest=Math.Max(Stamp(stats),Stamp(meta));
        return (DateTime.UtcNow.ToFileTimeUtc()-latest)/(double)TimeSpan.TicksPerSecond;
    }
    static bool NoWriter(string path){
        if(!File.Exists(path))return true;
        try{using(File.Open(path,FileMode.Open,FileAccess.Read,FileShare.Read)){return true;}}
        catch(IOException){return false;}
        catch(UnauthorizedAccessException){return false;}
    }
    public bool Safe(){return Quiet()>=3 && NoWriter(stats) && NoWriter(meta) && Quiet()>=3;}
}

sealed class Instance {
    public readonly Process Task;
    public readonly long Birth;
    public readonly string Exe;
    public readonly int Pid;
    public Instance(Process p,string path){
        Task=p;Exe=path;Pid=Task.Id;
        // Hold the original process handle. Never look up a different process for termination.
        IntPtr handle=p.Handle;
        Birth=p.StartTime.ToUniversalTime().ToFileTimeUtc();
    }
    public bool IsTarget(){
        if(Task.HasExited)return false;
        Task.Refresh();
        return Task.Id==Pid && Task.StartTime.ToUniversalTime().ToFileTimeUtc()==Birth
            && String.Equals(Task.MainModule.FileName,Exe,StringComparison.OrdinalIgnoreCase)
            && !Task.HasExited;
    }
    public bool StopIfSafe(Saves files){
        if(!IsTarget() || !files.Safe() || !IsTarget())return false;
        Task.Kill();
        return Task.WaitForExit(1200);
    }
}
sealed class CrashReports : IDisposable {
    public const string Filter="*[System[(EventID=1000) and Provider[@Name='Application Error']]] and *[EventData[Data[@Name='AppName']='bf1_no_drm.exe']]";
    EventLogWatcher watcher;
    int matched;
    public bool Seen {get{return Interlocked.CompareExchange(ref matched,0,0)!=0;}}
    public static bool Match(EventRecord e,int pid,long birth,string path){
        if(e.Id!=1000 || e.ProviderName!="Application Error")return false;
        var props=e.Properties;
        if(props.Count<11)return false;
        return String.Equals(props[10].Value as string,path,StringComparison.OrdinalIgnoreCase)
            && Convert.ToInt64(props[8].Value)==pid && Convert.ToInt64(props[9].Value)==birth;
    }
    public CrashReports(Instance instance){
        try {
            watcher=new EventLogWatcher(new EventLogQuery("Application",PathType.LogName,Filter));
            watcher.EventRecordWritten+=delegate(object sender,EventRecordWrittenEventArgs e){
                try{
                    using(var evt=e.EventRecord){
                        if(evt==null || !Match(evt,instance.Pid,instance.Birth,instance.Exe))return;
                        Interlocked.Exchange(ref matched,1);
                        Log.Line("fatal event PID="+instance.Pid+" code="+evt.Properties[6].Value+" offset="+evt.Properties[7].Value);
                    }
                }catch(Exception ex){Log.Line("event read: "+ex.Message);}
            };
            watcher.Enabled=true;
        }catch(Exception ex){Log.Line("event subscription unavailable: "+ex.Message);}
    }
    public void Dispose(){if(watcher!=null)watcher.Dispose();}
}