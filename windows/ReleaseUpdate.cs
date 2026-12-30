using System.Diagnostics;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace DeadLine;

// The UI can request an update, but never supplies a URL, digest, command or file path.
internal sealed record ReleaseUpdate(string Tag, string? Digest, long Size)
{
    public const string Repository = "https://github.com/WHG980624/DeadLine";
    const string Api = "https://api.github.com/repos/WHG980624/DeadLine/releases/latest";
    const string Asset = "DeadLine-Windows-x64.zip";
    public string Page => Repository + "/releases/tag/" + Tag;
    string Download => Repository + "/releases/download/" + Tag + "/" + Asset;
    static readonly HttpClient http = new(new HttpClientHandler { AllowAutoRedirect=false, UseCookies=false }) {
        Timeout = TimeSpan.FromMinutes(4)
    };

    internal static ReleaseUpdate? Parse(JsonElement json, string current)
    {
        if (json.GetProperty("draft").GetBoolean() || json.GetProperty("prerelease").GetBoolean()) return null;
        string tag = json.GetProperty("tag_name").GetString() ?? "";
        if (!Regex.IsMatch(tag, @"\Av(0|[1-9][0-9]{0,7})(\.(0|[1-9][0-9]{0,7})){2}\z") ||
            json.GetProperty("html_url").GetString() != Repository + "/releases/tag/" + tag)
            throw new InvalidDataException();
        if (Version.Parse(tag[1..]) <= Version.Parse(current)) return null;
        var release = new ReleaseUpdate(tag, null, 0);
        foreach (var a in json.GetProperty("assets").EnumerateArray()) {
            if (a.GetProperty("name").GetString() != Asset || a.GetProperty("state").GetString() != "uploaded" ||
                a.GetProperty("browser_download_url").GetString() != release.Download) continue;
            var size = a.GetProperty("size").GetInt64();
            string? digest = a.TryGetProperty("digest", out var d) ? d.GetString() : null;
            if (size is > 0 and <= 268435456 && digest != null && Regex.IsMatch(digest, @"\Asha256:[0-9a-f]{64}\z"))
                return release with { Size = size, Digest = digest[7..] };
        }
        return release; // No matching verified asset: offer only the official release page.
    }

    static HttpRequestMessage Request(string url) {
        var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.UserAgent.ParseAdd("DeadLine/" + ProductInfo.Version);
        return request;
    }

    internal static async Task<ReleaseUpdate?> Check() {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        using var request = Request(Api);
        using var response = await http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, timeout.Token);
        if (response.StatusCode == HttpStatusCode.NotFound) return null;
        response.EnsureSuccessStatusCode();
        await response.Content.LoadIntoBufferAsync(2_000_000, timeout.Token);
        using var json = JsonDocument.Parse(await response.Content.ReadAsByteArrayAsync(timeout.Token));
        return Parse(json.RootElement, ProductInfo.Version);
    }

    async Task DownloadTo(string archive) {
        using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(4));
        string url = Download;
        for (int i=0; i<4; i++) {
            using var request = Request(url);
            using var response = await http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, timeout.Token);
            if ((int)response.StatusCode is >=300 and <400 &&
                response.Headers.Location is {IsAbsoluteUri:true,Scheme:"https",IsDefaultPort:true,UserInfo:""} redirect &&
                redirect.Host is "release-assets.githubusercontent.com" or "objects.githubusercontent.com") {
                url = redirect.AbsoluteUri;
                continue;
            }
            response.EnsureSuccessStatusCode();
            await using var input = await response.Content.ReadAsStreamAsync(timeout.Token);
            await using var file = new FileStream(archive, FileMode.CreateNew, FileAccess.Write, FileShare.None);
            var buffer = new byte[81920];
            int count;
            while ((count=await input.ReadAsync(buffer, timeout.Token)) > 0) {
                if (file.Length + count > Size) throw new InvalidDataException();
                await file.WriteAsync(buffer.AsMemory(0,count), timeout.Token);
            }
            return;
        }
        throw new HttpRequestException();
    }

    static bool Allowed(string file) {
        if (file is "DeadLine.exe" or "Check.cmd" or "README.md" or "LICENSE.txt" or "START-HERE.txt" or "native/WebView2Loader.dll") return true;
        return Regex.IsMatch(file, @"\A(?:web/(?:icons/)?|readers/|licenses/)[a-zA-Z0-9_-][a-zA-Z0-9_.-]*\.(?:html|css|js|txt|png|svg)\z");
    }

    internal List<string> Unpack(string archive, string destination) {
        using var file = File.OpenRead(archive);
        if (file.Length != Size || Digest == null || Convert.ToHexStringLower(SHA256.HashData(file)) != Digest)
            throw new InvalidDataException("ZIP digest");
        file.Position = 0;
        using var zip = new ZipArchive(file, ZipArchiveMode.Read);
        const string prefix = "DeadLine-Windows-x64/";
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        long total = 0;
        foreach (var entry in zip.Entries) {
            if (entry.FullName.EndsWith('/') && entry.Length == 0) continue;
            if (!entry.FullName.StartsWith(prefix, StringComparison.Ordinal)) throw new InvalidDataException();
            string name = entry.FullName[prefix.Length..];
            if (!Allowed(name) || !names.Add(name) || names.Count > 512 || entry.Length > 268435456 ||
                (total += entry.Length) > 536870912) throw new InvalidDataException("Unsafe ZIP entry");
            var path = Path.Combine(destination,name);
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            entry.ExtractToFile(path, false);
        }
        string[] required = ["DeadLine.exe","native/WebView2Loader.dll","web/index.html","web/app.js","web/model.js",
                             "web/ui.js","web/tracking.js","web/style.css"];
        if (required.Concat(Portal.Sites.Values.Select(s => "readers/"+s.Reader+".js")).Any(item=>!names.Contains(item)))
            throw new InvalidDataException("Incomplete release");
        if (OperatingSystem.IsWindows()) {
            var info = FileVersionInfo.GetVersionInfo(Path.Combine(destination,"DeadLine.exe"));
            if (info.ProductName != "DeadLine" || new Version(info.FileMajorPart, info.FileMinorPart, info.FileBuildPart).ToString() != Tag[1..])
                throw new InvalidDataException("Unexpected product or version");
        }
        return names.ToList();
    }

    const string Helper = "DeadLine.Update.exe";
    const string Prefix = ".deadline-update-";
    const string Ready = @"Local\DeadLine.Update.";
    const string Started = @"Local\DeadLine.Started.";

    // A running Windows executable can't replace itself. Use a copy of the
    // existing single-file build, with no script, shell command or elevation.
    internal async Task StartInstall() {
        var exe = Environment.ProcessPath!;
        if (Digest == null || Version.Parse(Tag[1..]) <= Version.Parse(ProductInfo.Version) ||
            !Path.GetFileName(exe).Equals("DeadLine.exe", StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException();
        string id = Guid.NewGuid().ToString("N");
        string stage = Path.Combine(AppContext.BaseDirectory, Prefix + id);
        Directory.CreateDirectory(stage);
        try {
            var archive = Path.Combine(stage, "release.zip");
            await DownloadTo(archive);
            var helper = Path.Combine(stage, Helper);
            File.Copy(exe, helper);
            using var ready = new EventWaitHandle(false,EventResetMode.AutoReset,Ready+id);
            var start = new ProcessStartInfo(helper) {
                UseShellExecute=false, WorkingDirectory=stage,
                ArgumentList={"--finish-release", Environment.ProcessId.ToString(), Tag, Digest}
            };
            using var worker = Process.Start(start) ?? throw new IOException();
            // Do not quit until the helper has validated and extracted the ZIP.
            var ok = await Task.Run(() => {
                for (int i=0;i<240 && !worker.HasExited;i++) if (ready.WaitOne(250)) return true;
                return false;
            });
            if (!ok) throw new InvalidDataException();
        } catch {
            try { Directory.Delete(stage, true); } catch (IOException) { }
            throw;
        }
    }

    // Derive the install location exclusively from the verified running
    // parent. Neither the WebView nor the command line supplies paths.
    [System.Runtime.Versioning.SupportedOSPlatform("windows")]
    internal static void Finish(string[] args, Action<string> failed) {
        var stage = new DirectoryInfo(AppContext.BaseDirectory);
        if (args.Length != 4 || !int.TryParse(args[1], out var pid) ||
            Path.GetFileName(Environment.ProcessPath) != Helper || !stage.Name.StartsWith(Prefix,StringComparison.Ordinal) ||
            !Guid.TryParseExact(stage.Name[Prefix.Length..],"N",out var id) ||
            (stage.Attributes & FileAttributes.ReparsePoint) != 0 ||
            !Regex.IsMatch(args[2],@"\Av[0-9]+\.[0-9]+\.[0-9]+\z") ||
            Version.Parse(args[2][1..]) <= Version.Parse(ProductInfo.Version)) throw new InvalidDataException();
        string root = stage.Parent!.FullName, app = Path.Combine(root, "DeadLine.exe");
        using var parent = Process.GetProcessById(pid);
        if (!string.Equals(parent.MainModule?.FileName, app, StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException();
        var archive = Path.Combine(stage.FullName,"release.zip");
        var release = new ReleaseUpdate(args[2],args[3],new FileInfo(archive).Length);
        string next = Path.Combine(stage.FullName, "new"), backup = Path.Combine(stage.FullName, "old");
        var files = release.Unpack(archive,next);
        File.Delete(archive);
        using var ready = EventWaitHandle.OpenExisting(Ready+id.ToString("N"));
        ready.Set();
        if (!parent.WaitForExit(30000)) throw new TimeoutException();
        void Restart(bool updated) {
            using var started = new EventWaitHandle(false, EventResetMode.AutoReset, Started+id.ToString("N"));
            var info = new ProcessStartInfo(app) { WorkingDirectory=root, UseShellExecute=false };
            if (updated) {
                info.ArgumentList.Add("--cleanup-release");
                info.ArgumentList.Add(id.ToString("N"));
            }
            using var instance = Process.Start(info) ?? throw new IOException();
            if (!updated) return;
            // Only discard backups once the new UI has loaded its local data.
            for (int i=0;i<240 && !instance.HasExited;i++) if (started.WaitOne(250)) return;
            if (!instance.HasExited) throw new StartupTimeout();
            throw new IOException("New version exited before ready");
        }
        try {
            ApplyFiles(root,next,backup,files,()=>Restart(true));
        } catch (Exception e) when (e is AggregateException or StartupTimeout) {
            failed("未能确认更新完成。请退出应用并检查安装目录。旧版备份保存在\n" + backup);
            return;
        } catch {
            failed("更新失败，已恢复旧版本。请从 GitHub Releases 重新下载安装包。");
            Restart(false);
            return;
        }
        try { Directory.Delete(backup,true); Directory.Delete(next,true); } catch (IOException) { }
    }

    // Only replace files from this release. Preserve unrelated files, including
    // other programs if the original ZIP was extracted into a shared folder.
    internal static void ApplyFiles(string root,string next,string backup,IEnumerable<string> files,Action restart) {
        var changed = new Stack<(string target,string? saved)>();
        Directory.CreateDirectory(backup);
        try {
            foreach (var name in files.OrderBy(f=>f=="DeadLine.exe")) {
                if (!Allowed(name)) throw new InvalidDataException();
                var target=Path.Combine(root,name);
                var source=Path.Combine(next,name);
                string path=root;
                foreach (var part in name.Split('/')) {
                    path=Path.Combine(path,part);
                    if ((File.Exists(path)||Directory.Exists(path)) && (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0)
                        throw new IOException("Linked destination");
                }
                Directory.CreateDirectory(Path.GetDirectoryName(target)!);
                if (File.Exists(target)) {
                    string saved=Path.Combine(backup,name);
                    Directory.CreateDirectory(Path.GetDirectoryName(saved)!);
                    File.Replace(source,target,saved);
                    changed.Push((target,saved));
                } else {
                    File.Move(source,target);
                    changed.Push((target,null));
                }
            }
            restart();
        } catch (StartupTimeout) {
            // Never replace files underneath a process that is still running.
            throw;
        } catch (Exception error) {
            var failures = new List<Exception>();
            foreach (var (target,saved) in changed) {
                try {
                    if (saved!=null) File.Move(saved,target,true);
                    else File.Delete(target);
                } catch (Exception rollback) { failures.Add(rollback); }
            }
            if (failures.Count > 0) throw new AggregateException([error,..failures]);
            throw;
        }
    }

    sealed class StartupTimeout : Exception {}

    [System.Runtime.Versioning.SupportedOSPlatform("windows")]
    internal static async Task ConfirmStarted(string id) {
        if (!Guid.TryParseExact(id,"N",out _)) return;
        if (!EventWaitHandle.TryOpenExisting(Started+id, out var started)) return;
        using (started) started.Set();
        var stage = Path.Combine(AppContext.BaseDirectory,Prefix+id);
        for (int i=0;i<12;i++) {
            await Task.Delay(500).ConfigureAwait(false);
            try {
                if (!Directory.Exists(stage) || (File.GetAttributes(stage)&FileAttributes.ReparsePoint)!=0) return;
                File.Delete(Path.Combine(stage,Helper));
                Directory.Delete(stage,false);
                return;
            } catch (IOException) { } catch (UnauthorizedAccessException) { return; }
        }
    }
}
