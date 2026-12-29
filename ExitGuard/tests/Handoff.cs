using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows.Forms;
class Handoff {
    [STAThread]
    public static int Main(){
        var path=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Fixture.exe");
        using(var game=Process.Start(new ProcessStartInfo(path,"spawn"){UseShellExecute=false,CreateNoWindow=true}))
        using(var ping=new EventWaitHandle(false,EventResetMode.AutoReset)){
            try{
                var clock=Stopwatch.StartNew();
                using(var app=new Guard(new Instance(game,path),ping))
                using(var timeout=new System.Windows.Forms.Timer{Interval=7100}){
                    timeout.Tick+=delegate{timeout.Stop();app.ExitThread();};
                    timeout.Start();
                    Application.Run(app);
                    timeout.Stop();
                }
                var childId=File.ReadAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"fixture-child.txt"));
                if(!File.ReadAllText(Path.Combine(Log.Folder,"guard.log")).Contains("exited PID="+childId+" exit=0x00000000")){Console.WriteLine("FAIL guard quit with the bootstrapper");return 3;}
                if(!game.HasExited || game.ExitCode!=0 || clock.ElapsedMilliseconds>6800 || clock.ElapsedMilliseconds<3050){
                    Console.WriteLine("FAIL: launcher did not detach after normal child exit.");return 1;
                }
                if(!File.ReadAllText(Path.Combine(Log.Folder,"guard.log")).Contains("exited PID="+game.Id+" exit=0x00000000"))return 2;
                Console.WriteLine("PASS bootstrapper to same-path live child, guard retained through final exit");return 0;
            }finally{if(!game.HasExited){game.Kill();game.WaitForExit(2000);}}
        }
    }
}