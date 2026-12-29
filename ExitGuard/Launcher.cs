using System;
using System.IO;
using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;
using System.Threading;
using System.Runtime.InteropServices;

static class Launcher {
    internal const string Root=@"Q:\BF1Launcher\MSK-5161504";
    internal const string Game=Root+@"\bf1_no_drm.exe";
    public static bool Valid(string[] args){
        return args.Length==2 && args[0]=="-dataPath" && (args[1]=="./ModData/EmperorV3"||args[1]=="./ModData/EmperorV2-P3"||args[1]=="./ModData/EmperorV2-P2"||args[1]=="./ModData/EmperorV2");
    }
    static Process Locate(){
        int session=Process.GetCurrentProcess().SessionId;
        foreach(var p in Process.GetProcessesByName("bf1_no_drm")){
            try{
                if(!p.HasExited && p.SessionId==session && String.Equals(p.MainModule.FileName,Game,StringComparison.OrdinalIgnoreCase))return p;
            }catch(InvalidOperationException){}
            p.Dispose();
        }
        return null;
    }
    [STAThread] public static int Main(string[] args) {
        try{
            if(!Valid(args))throw new ArgumentException("请从原来的「战地1 离线人机版」图标启动。");
            string data=Path.GetFullPath(Path.Combine(Root,args[1]));
            if(!File.Exists(Game)||!Directory.Exists(Path.Combine(data,"Data"))||!File.Exists(Path.Combine(data,@"Patch\layout.toc")))
                throw new FileNotFoundException("找不到游戏或所选的模组目录，未启动。");
            bool first;
            using(var one=new Mutex(true,@"Local\Afires.OfflineExitGuard.5161504",out first))
            using(var ping=new EventWaitHandle(false,EventResetMode.AutoReset,@"Local\Afires.OfflineExitGuard.Open.5161504")){
                if(!first){ping.Set();return 0;}
                Process existing=Locate();
                var info=new ProcessStartInfo(Game,"-dataPath \""+args[1]+"\""){WorkingDirectory=Root,UseShellExecute=false};
                using(var p=existing??Process.Start(info)){
                    if(p==null||p.HasExited)return 0;
                    var game=new Instance(p,Game);
                    if(!game.IsTarget())return 2;
                    Application.EnableVisualStyles();
                    Log.Line((existing==null?"launched ":"adopted ")+"pid="+game.Pid+" birth="+game.Birth+" pack="+args[1]);
                    using(var app=new Guard(game,ping)){
                        if(existing!=null)ping.Set();
                        Application.Run(app);
                    }
                }
            }
            return 0;
        }catch(Exception ex){
            Log.Line("startup: "+ex.Message);
            MessageBox.Show(ex.Message,"战地 1 离线启动",MessageBoxButtons.OK,MessageBoxIcon.Warning);
            return 1;
        }
    }
}

sealed class Hotkey : NativeWindow, IDisposable {
    [DllImport("user32.dll",SetLastError=true)] static extern bool RegisterHotKey(IntPtr wnd,int id,uint modifiers,uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr wnd,int id);
    readonly Action action;
    public readonly bool Active;
    public Hotkey(Action request){
        action=request;
        CreateHandle(new CreateParams{Parent=new IntPtr(-3)});
        Active=RegisterHotKey(Handle,61,0x4006,(uint)Keys.F11);
    }
    protected override void WndProc(ref Message m){
        if(m.Msg==0x0312 && m.WParam.ToInt32()==61){action();return;}
        base.WndProc(ref m);
    }
    public void Dispose(){if(Active)UnregisterHotKey(Handle,61);DestroyHandle();}
}

sealed class Guard : ApplicationContext {
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
    [DllImport("user32.dll",SetLastError=true)] static extern IntPtr SendMessageTimeout(IntPtr h,uint m,IntPtr a,IntPtr b,uint flags,uint ms,out UIntPtr result);
    ExitPolicy policy=new ExitPolicy();
    readonly Stopwatch clock=Stopwatch.StartNew();
    Instance game;
    readonly Instance original;
    Saves saves;
    CrashReports reports;
    readonly EventWaitHandle ping;
    readonly Hotkey key;
    readonly NotifyIcon tray;
    readonly ContextMenuStrip menu;
    readonly Icon icon;
    readonly System.Windows.Forms.Timer tick;
    double stateStart=0,lastRequest=double.NegativeInfinity;
    bool fatal=false,dialog=false,paired=false,notified=false;
    UI state=UI.Missing;
    IntPtr lastWindow;
    public Guard(Instance task,EventWaitHandle second){
        game=original=task;ping=second;
        saves=new Saves(Path.Combine(Launcher.Root,"bf1stats.bin"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),@"Battlefield 1\settings\meta.xml"),game.Birth);
        reports=new CrashReports(game);
        key=new Hotkey(delegate{Request(false);});
        menu=new ContextMenuStrip();
        menu.Items.Add("请求正常退出",null,delegate{Request(true);});
        menu.Items.Add("结束卡住的游戏…",null,delegate{ConfirmExit();});
        icon=Icon.ExtractAssociatedIcon(Launcher.Game)??(Icon)SystemIcons.Application.Clone();
        tray=new NotifyIcon{Icon=icon,ContextMenuStrip=menu,Text=key.Active?"战地 1 离线版 | Ctrl+Shift+F11 退出":"战地 1 离线版 | 右键退出",Visible=true};
        tray.DoubleClick+=delegate{ConfirmExit();};
        tick=new System.Windows.Forms.Timer{Interval=900};
        tick.Tick+=delegate{Update();};
        tick.Start();
        Log.Line("hotkey="+key.Active);
    }
    bool Mine(IntPtr h){
        uint owner;
        return h!=IntPtr.Zero && IsWindow(h) && GetWindowThreadProcessId(h,out owner)!=0 && owner==game.Pid;
    }
    UI Observe(){
        game.Task.Refresh();
        var h=game.Task.MainWindowHandle;
        if(!Mine(h)){
            // An extant but hidden window can be a fullscreen transition.
            if(Mine(lastWindow))return UI.Minimized;
            return UI.Missing;
        }
        lastWindow=h;
        if(IsIconic(h))return UI.Minimized;
        UIntPtr reply;
        return SendMessageTimeout(h,0,IntPtr.Zero,IntPtr.Zero,0x0002|0x0020,350,out reply)==IntPtr.Zero?UI.Stalled:UI.Ready;
    }
    void Request(bool fromTray){
        try{
            if(!game.IsTarget())return;
            double now=clock.Elapsed.TotalSeconds;
            bool repeat=now-lastRequest<=6;
            if(!fromTray && !Mine(GetForegroundWindow()) && !repeat && !((state==UI.Stalled||state==UI.Missing)&&now-stateStart>=6))return;
            if(fromTray && repeat){ConfirmExit();return;}
            policy.Request(now);lastRequest=now;
            if(!repeat)game.Task.CloseMainWindow();
            Log.Line(repeat?"explicit repeated exit":"requested normal close");
            if(!repeat && !game.Task.HasExited && key.Active)
                tray.ShowBalloonTip(4000,"已请求退出战地 1","若卡住，6 秒内再次按 Ctrl+Shift+F11 确认结束本局。",ToolTipIcon.Info);
        }catch(Exception ex){Log.Line("close: "+ex.Message);}
    }
    void ConfirmExit(){
        if(dialog||game.Task.HasExited)return;
        dialog=true;
        try{
            if(MessageBox.Show("战地 1 离线版仍在运行。要结束这一局吗？未保存的进度可能丢失。","战地 1 退出保护",MessageBoxButtons.YesNo,MessageBoxIcon.Warning,MessageBoxDefaultButton.Button2)==DialogResult.Yes){
                double now=clock.Elapsed.TotalSeconds;
                policy.Request(now);policy.Request(now);
                Log.Line("explicit force confirmed");
            }
        }finally{dialog=false;}
    }
    bool FollowChild(){
        if(game.Task.ExitCode!=0 || clock.Elapsed.TotalSeconds>90)return false;
        long end=game.Task.ExitTime.ToUniversalTime().ToFileTimeUtc();
        int session=Process.GetCurrentProcess().SessionId;
        using(var q=new System.Management.ManagementObjectSearcher("SELECT ProcessId FROM Win32_Process WHERE ParentProcessId="+game.Pid))
        using(var rows=q.Get()){
            foreach(System.Management.ManagementObject row in rows){
                Process candidate=null;
                try{
                    candidate=Process.GetProcessById(Convert.ToInt32(row["ProcessId"]));
                    if(candidate.HasExited || candidate.SessionId!=session)continue;
                    var next=new Instance(candidate,game.Exe);
                    if(next.Birth<game.Birth || next.Birth>end || !next.IsTarget())continue;
                    var newReports=new CrashReports(next);
                    reports.Dispose();
                    if(game!=original)game.Task.Dispose();
                    Log.Line("handoff "+game.Pid+" -> "+next.Pid+" birth="+next.Birth);
                    game=next;candidate=null;reports=newReports;
                    saves=new Saves(Path.Combine(Launcher.Root,"bf1stats.bin"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),@"Battlefield 1\settings\meta.xml"),game.Birth);
                    policy=new ExitPolicy();fatal=false;paired=false;notified=false;
                    state=UI.Missing;lastWindow=IntPtr.Zero;stateStart=clock.Elapsed.TotalSeconds;lastRequest=double.NegativeInfinity;
                    return true;
                }catch(Exception ex){Log.Line("handoff candidate: "+ex.Message);}
                finally{if(candidate!=null)candidate.Dispose();}
            }
        }
        return false;
    }
    void Update(){
        try{
            if(game.Task.HasExited){
                Log.Line("exited PID="+game.Pid+" exit=0x"+game.Task.ExitCode.ToString("X8")+" uptime="+(int)clock.Elapsed.TotalSeconds);
                if(FollowChild())return;
                tick.Stop();ExitThread();return;
            }
            if(dialog)return;
            if(ping.WaitOne(0)){ConfirmExit();return;}
            double now=clock.Elapsed.TotalSeconds;
            if(!fatal&&reports.Seen){fatal=true;policy.Fatal(now);}
            UI current=Observe();
            if(current!=state){state=current;stateStart=now;Log.Line("window="+state);}
            bool pair=saves.Paired();
            if(pair!=paired){paired=pair; Log.Line("stats and metadata saved together="+pair);}
            double stale=now-stateStart;
            if(state==UI.Stalled && stale>=30 && !notified){
                notified=true;
                tray.ShowBalloonTip(5500,"战地 1 持续无响应","可右键托盘图标结束本局，或再次双击原桌面图标。",ToolTipIcon.Warning);
            }
            if(state==UI.Ready)notified=false;
            if(policy.ShouldStop(now,state,stale,saves.Quiet(),pair)){
                if(!fatal && !policy.Pending(now) && Observe()!=UI.Missing)return;
                if(game.StopIfSafe(saves))Log.Line("confirmed cleanup pid="+game.Pid+" state="+state+" fatal="+fatal+" requested="+policy.Pending(now));
            }
        }catch(Exception ex){Log.Line("tick: "+ex.Message);if(game.Task.HasExited)ExitThread();}
    }
    protected override void Dispose(bool disposing){
        if(disposing){
            tick.Stop();tick.Dispose();tray.Visible=false;tray.Dispose();
            menu.Dispose();icon.Dispose();key.Dispose();reports.Dispose();if(game!=original)game.Task.Dispose();
        }
        base.Dispose(disposing);
    }
}