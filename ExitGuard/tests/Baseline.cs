enum UI {Ready,Minimized,Stalled,Missing}
class ExitPolicy {
 public void Request(double now){}
 public void Fatal(double now){}
 public bool ShouldStop(double now,UI ui,double stale,double quiet,bool pair){return false;}
}