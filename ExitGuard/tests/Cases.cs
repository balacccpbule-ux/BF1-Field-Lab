using System;
using System.IO;
using System.Diagnostics;
class Cases {
    static int errors=0, total=0;
    static void Test(string name, bool ok){total++; if(!ok){Console.WriteLine("FAIL "+name);errors++;}}
    public static int Main(){
        var clear=new ExitPolicy();
        Test("no kill on load",!clear.ShouldStop(300,UI.Missing,500,500,true));
        Test("responsive window",!clear.ShouldStop(301,UI.Ready,500,500,true));
        Test("do not treat minimized as stopped",!clear.ShouldStop(360,UI.Minimized,50,100,true));
        Test("save plus long map load is not exit",!clear.ShouldStop(480,UI.Stalled,120,90,true));
        Test("orphan without exit evidence",!clear.ShouldStop(500,UI.Missing,19,90,true));
        Test("returning to menu",!clear.ShouldStop(503,UI.Ready,0,100,true));
        Test("transient switch",!clear.ShouldStop(508,UI.Missing,5,8,true));
        Test("requires stable saves",!clear.ShouldStop(515,UI.Missing,12,1,true));
        Test("close orphan after correlated save",clear.ShouldStop(518,UI.Missing,15,10,true));
        var requested=new ExitPolicy();
        requested.Request(10);
        Test("grace for close", !requested.ShouldStop(12,UI.Stalled,4,50,false));
        Test("dialog gets time", !requested.ShouldStop(22,UI.Ready,0,50,false));
        Test("explicit close on hang",requested.ShouldStop(23,UI.Stalled,11,50,false));
        Test("expired request", !requested.ShouldStop(60,UI.Stalled,22,80,false));
        var fatal=new ExitPolicy();fatal.Fatal(100);
        Test("let WER report",!fatal.ShouldStop(103,UI.Ready,0,50,false));
        Test("fatal left running",fatal.ShouldStop(111,UI.Ready,0,50,false));
        Test("wait for active save even after crash",!fatal.ShouldStop(121,UI.Missing,9,1,false));
        var manual=new ExitPolicy();manual.Request(11);manual.Request(13);
        Test("repeat requests fast exit",manual.ShouldStop(16,UI.Ready,0,4,false));
        Test("repeat never interrupts active writes",!manual.ShouldStop(16,UI.Ready,0,1,false));
        Test("close intent cancelled on recovery", !requested.ShouldStop(70,UI.Ready,0,100,false));
        Console.WriteLine("Policy: {0}/{1} passed",total-errors,total);
        return errors==0?0:1;
    }
}