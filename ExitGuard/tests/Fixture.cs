using System;using System.IO;using System.Threading;using System.Diagnostics;
class Fixture { static void Main(string[] args){
  if(args.Length==1 && args[0]=="spawn"){
    Thread.Sleep(600);
    using(var child=Process.Start(new ProcessStartInfo(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Fixture.exe"),"2600"){UseShellExecute=false,CreateNoWindow=true})){
      File.WriteAllText(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"fixture-child.txt"),child.Id.ToString());
    }
    Thread.Sleep(250);return;
  }
  Thread.Sleep(args.Length==0?22000:int.Parse(args[0]));
}}