using System;
enum UI { Ready, Minimized, Stalled, Missing }

sealed class ExitPolicy {
    double last=double.NegativeInfinity, fatal=double.PositiveInfinity;
    bool seen, confirm;
    public void Request(double now){
        confirm=now>=last && now-last<=6;
        last=now;
    }
    public void Fatal(double now){fatal=Math.Min(fatal,now);}
    public bool Pending(double now){return now-last<=30 || now>=fatal;}
    public bool ShouldStop(double now,UI ui,double stale,double quiet,bool pair){
        if(ui==UI.Ready || ui==UI.Minimized) seen=true;
        if(quiet<3) return false;
        if(now-fatal>=8) return true;
        double elapsed=now-last;
        if(elapsed>=0 && elapsed<=30){
            if(confirm && elapsed>=1) return true;
            if(elapsed>=8 && stale>=6 && (ui==UI.Stalled||ui==UI.Missing)) return true;
        }
        // Losing focus, a stalled window or an ordinary save alone never triggers automatic cleanup.
        return seen && pair && ui==UI.Missing && stale>=12 && quiet>=6 && quiet<=45;
    }
}