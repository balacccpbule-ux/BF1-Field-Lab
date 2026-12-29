using System;using System.IO;
class LogCheck {
 public static int Main(){
    var id=Guid.NewGuid().ToString("N");
    Log.Line("Storage check "+id);
    if(!File.ReadAllText(Path.Combine(Log.Folder,"guard.log")).Contains(id)) return 1;
    Console.WriteLine("PASS local session log");
    return 0;
 }
}