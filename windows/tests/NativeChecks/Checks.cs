using System.Drawing;
using System.Text.Json;
using DeadLine;

int total = 0;
void Check(bool accepted, string label) {
    if (!accepted) throw new InvalidOperationException(label);
    total++;
}
foreach (double scale in new[] {1, 1.25, 1.50, 1.75, 2.0}) {
    foreach (var r in new[]{new Rectangle(0,0,1920,1032), new Rectangle(-1366,0,1366,728),
             new Rectangle(48,-900,1552,900),new Rectangle(0,48,1280,672)}) {
        int gap = (int)Math.Round(8*scale);
        var b=PanelPlacement.Bounds(r,new Point(r.Right-34,r.Bottom+10),scale,true);
        Check(r.Contains(b) && b.Bottom==r.Bottom-gap && b.Right==r.Right-gap,"bottom taskbar");
        var top=PanelPlacement.Bounds(r,new Point(r.Right-34,r.Top-12),scale,true);
        Check(r.Contains(top) && top.Top==r.Top+gap,"top taskbar");
        var left=PanelPlacement.Bounds(r,new Point(r.Left-10,r.Top+200),scale,true);
        Check(r.Contains(left) && left.Left==r.Left+gap,"left taskbar");
        var right=PanelPlacement.Bounds(r,new Point(r.Right+5,r.Bottom-20),scale,true);
        Check(r.Contains(right) && right.Right==r.Right-gap,"right taskbar");
        Check(PanelPlacement.Bounds(r,Point.Empty,scale,false)==b,"standalone launch");
    }
}
foreach (var p in Portal.Sites.Values) {
    var host=new Uri(p.Home).Host;
    Check(p.Allows(p.Home) && (p.Login==""||p.Allows(p.Login)), "login");
    Check(!p.Allows("http://"+host+"/"), "https only");
    Check(!p.Allows("https://"+host+".example.org/home"),"host");
    Check(!p.Allows("https://"+host+":444/"),"port");
    Check(!p.Allows("https://test@"+host+"/"),"userinfo");
    if (p.Login!="")Check(!p.Allows(p.Login,true),"never inspect login form");
}
Check(!Portal.Sites["elsevier"].Allows(Portal.Sites["elsevier"].Home,true),"query");
Check(!Portal.Sites["cmt"].Allows("https://cmt3.research.microsoft.com/User/Login",true),"CMT author only");
Check(!Portal.Sites["ieee"].Allows("https://services10.ieee.org/login",true),"SSO");
Check(Portal.Sites["openreview"].Allows("https://openreview.net/tasks",true),"Tasks");
if (args.Contains("--feeds")) {
    foreach (var key in new[]{"conf","codex","codexHistory","agy","agyHistory","claude"}) {
        object value=await PublicFeed.Read(key);
        Check(value is JsonElement json && json.ValueKind==JsonValueKind.Object,key);
        Console.WriteLine("OK "+key);
    }
}
Console.WriteLine($"Passed {total} checks.");
