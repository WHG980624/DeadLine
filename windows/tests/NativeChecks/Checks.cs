using System.Drawing;
using System.IO.Compression;
using System.Security.Cryptography;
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
void Reject(Action action,string label) {
    try { action(); } catch (InvalidDataException) { Check(true,label); return; }
    throw new InvalidOperationException(label);
}
var repo = ReleaseUpdate.Repository;
var metadata = new {tag_name="v1.10.0",draft=false,prerelease=false,html_url=repo+"/releases/tag/v1.10.0",
    assets=new[]{new {name="DeadLine-Windows-x64.zip",state="uploaded",size=500,
    browser_download_url=repo+"/releases/download/v1.10.0/DeadLine-Windows-x64.zip",digest="sha256:"+new string('a',64)}}};
string payload = JsonSerializer.Serialize(metadata);
ReleaseUpdate? Parse(string json, string local="1.9.9") {
    using var doc=JsonDocument.Parse(json);
    return ReleaseUpdate.Parse(doc.RootElement,local);
}
Check(Parse(payload)?.Digest!=null,"stable release with digest");
Check(Parse(payload,"1.10.0")==null&&Parse(payload,"1.11.0")==null,"never downgrade");
Check(Parse(payload.Replace("\"draft\":false","\"draft\":true"))==null,"skip draft");
Check(Parse(payload.Replace("\"prerelease\":false","\"prerelease\":true"))==null,"skip prerelease");
Check(Parse(payload.Replace("sha256:","sha1:")) is {Digest:null},"missing digest only links to official release");
Check(Parse(payload.Replace("/download/","/other/")) is {Digest:null},"ignore unexpected asset link");
Reject(()=>Parse(payload.Replace(repo,"https://github.com/some/other")),"reject wrong repository");
Reject(()=>Parse(payload.Replace("v1.10.0","v1.10.0-beta")),"reject nonstable tag");
string temp = Directory.CreateTempSubdirectory("DeadLine-test-").FullName;
try {
    var root=Directory.CreateDirectory(Path.Combine(temp,"app")).FullName;
    var next=Directory.CreateDirectory(Path.Combine(temp,"next")).FullName;
    var backup=Path.Combine(temp,"backup");
    string exe=Path.Combine(root,"DeadLine.exe"),user=Path.Combine(root,"unrelated.txt");
    File.WriteAllText(exe,"original");
    File.WriteAllText(user,"untouched");
    void Prepare() {
        File.WriteAllText(Path.Combine(next,"DeadLine.exe"),"new");
        File.WriteAllText(Path.Combine(next,"LICENSE.txt"),"extra");
    }
    Prepare();
    string[] files=["DeadLine.exe","LICENSE.txt"];
    try { ReleaseUpdate.ApplyFiles(root,next,backup,files,()=>throw new IOException()); }
    catch (IOException) { }
    Check(File.ReadAllText(exe)=="original" && !File.Exists(Path.Combine(root,"LICENSE.txt")),"rollback on launch failure");
    Prepare();
    ReleaseUpdate.ApplyFiles(root,next,backup,files,()=>Check(File.ReadAllText(exe)=="new","swap files before restart"));
    Check(File.ReadAllText(user)=="untouched" && File.ReadAllText(Path.Combine(backup,"DeadLine.exe"))=="original","preserve unrelated files and backup");
    var archive=Path.Combine(temp,"bad.zip");
    using (var zip=ZipFile.Open(archive,ZipArchiveMode.Create)) zip.CreateEntry("DeadLine-Windows-x64/../../outside.js");
    var hash=Convert.ToHexStringLower(SHA256.HashData(File.ReadAllBytes(archive)));
    var bad=new ReleaseUpdate("v1.10.0",hash,new FileInfo(archive).Length);
    Reject(()=>bad.Unpack(archive,next),"prevent path traversal");
    var pos=Array.IndexOf(args,"--release-fixture");
    if (pos>=0) {
        string dir=args[pos+1], file=Path.Combine(dir,"DeadLine-Windows-x64.zip");
        var release=Parse(File.ReadAllText(Path.Combine(dir,"latest.json")),"0.0.0")!;
        var names=release.Unpack(file,Path.Combine(temp,"release"));
        Check(names.Contains("DeadLine.exe")&&names.Contains("readers/IEEE.js"),"real package layout and digest");
        Reject(()=>(release with {Digest=new string('0',64)}).Unpack(file,next),"reject wrong digest");
    }
} finally { Directory.Delete(temp,true); }
if (args.Contains("--feeds")) {
    foreach (var key in new[]{"conf","codex","codexHistory","agy","agyHistory","claude"}) {
        object value=await PublicFeed.Read(key);
        Check(value is JsonElement json && json.ValueKind==JsonValueKind.Object,key);
        Console.WriteLine("OK "+key);
    }
}
Console.WriteLine($"Passed {total} checks.");
