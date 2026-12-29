using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace DeadLine;

// Separate browser data directories. Only the local shell has a native message bridge.
internal sealed class PortalService(string root, Form owner, Func<bool> available) : IDisposable
{
    readonly Dictionary<string,AuthorWindow> running = [];
    public async Task<object> Run(JsonElement data) {
        string id = data.GetProperty("provider").GetString() ?? "";
        string mode = data.GetProperty("mode").GetString() ?? "";
        if (!Portal.Sites.TryGetValue(id, out var site) || mode is not ("login" or "refresh" or "clear"))
            throw new UserIssue("unsupported");
        if (running.TryGetValue(id, out var current)) {
            if (current.Visible) current.Activate();
            throw new UserIssue("busy");
        }
        using var window = new AuthorWindow(root, site, available) { Icon = owner.Icon };
        running.Add(id, window);
        try {
            return await window.Start(id, mode);
        } finally { running.Remove(id); }
    }
    public void Dispose() {
        foreach (var item in running.Values.ToArray()) { item.Cancel(); item.Dispose(); }
    }
}

internal sealed class AuthorWindow : Form
{
    readonly WebView2 browser = new() { Dock = DockStyle.Fill };
    readonly Label info = new() { Dock=DockStyle.Fill, TextAlign=ContentAlignment.MiddleLeft, AutoEllipsis=true };
    readonly Button sync = new() { Text="同步投稿", Width=108, Dock=DockStyle.Right };
    readonly Button home = new() { Text="作者主页", Width=96, Dock=DockStyle.Right };
    readonly Button reload = new() { Text="刷新", Width=64, Dock=DockStyle.Right };
    readonly TaskCompletionSource<object> done = new(TaskCreationOptions.RunContinuationsAsynchronously);
    readonly Portal site;
    readonly string root, script;
    readonly Func<bool> available;
    CoreWebView2 Core => browser.CoreWebView2;
    bool loading, failed, busy;
    DateTime until;

    public AuthorWindow(string root, Portal site, Func<bool> available) {
        this.root = root; this.site = site; this.available = available;
        script = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "readers", site.Reader + ".js")).Trim().TrimEnd(';');
        ClientSize = new(1130, 760);
        MinimumSize = new(640,420);
        AutoScaleMode = AutoScaleMode.Dpi;
        StartPosition = FormStartPosition.CenterScreen;
        Text = "DeadLine  ·  " + new Uri(site.Home).Host;
        var bar = new Panel { Height=55, Padding=new Padding(12,8,12,8), Dock=DockStyle.Top };
        bar.Controls.AddRange([info, reload, home, sync]);
        Controls.AddRange([browser,bar]);
        info.Text = "正在打开官网…";
        sync.Enabled = home.Enabled = reload.Enabled = false;
        FormClosed += (_,_) => Cancel();
        home.Click += (_,_) => Go(site.Home);
        reload.Click += (_,_) => Core.Reload();
        sync.Click += async (_,_) => {
            if (busy) return;
            busy = true; sync.Enabled=home.Enabled=reload.Enabled=false;
            info.Text = "正在读取作者页面，请稍候…";
            try { done.TrySetResult(await ReadSubmissions(true)); }
            catch (Exception ex) {
                if (IsDisposed) return;
                busy = false; sync.Enabled=home.Enabled=reload.Enabled=true;
                info.Text = ex.Message switch {
                    "limit" => "官网暂时限制访问，请稍后重试。",
                    "partial" => "列表不完整，请清除筛选后重试。",
                    "verify" => "请先在官网完成验证。",
                    "network" or "timeout" => "官网响应较慢，请刷新后再同步。",
                    _ => "请登录并打开 " + site.Hint + "，列表加载后再同步。"
                };
            }
        };
    }
    public void Cancel() => done.TrySetException(new UserIssue("cancel"));
    void Go(string url) {
        if (!site.Allows(url)) throw new UserIssue("unsupported");
        failed = false; loading = true;
        Core.Navigate(url);
    }

    public async Task<object> Start(string id, string mode) {
        // A hidden Form also needs a real HWND for the WebView2 controller.
        if (mode == "login") Show(); else { _ = Handle; _ = browser.Handle; }
        var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(root, "Sessions", id));
        if (IsDisposed) throw new UserIssue("cancel");
        await browser.EnsureCoreWebView2Async(env);
        if (IsDisposed) throw new UserIssue("cancel");
        Core.Settings.AreDevToolsEnabled = false;
        Core.Settings.AreHostObjectsAllowed = false;
        Core.Settings.IsWebMessageEnabled = false;
        Core.Settings.IsPasswordAutosaveEnabled = false;
        Core.Settings.IsGeneralAutofillEnabled = false;
        Core.Settings.AreDefaultContextMenusEnabled = false;
        Core.DownloadStarting += (_,e) => e.Cancel = true;
        Core.LaunchingExternalUriScheme += (_,e) => e.Cancel = true;
        Core.PermissionRequested += (_,e) => e.State = CoreWebView2PermissionState.Deny;
        Core.NewWindowRequested += (_,e) => {
            e.Handled = true;
            if (e.IsUserInitiated && site.Allows(e.Uri)) Go(e.Uri);
        };
        Core.NavigationStarting += (_,e) => {
            if (!site.Allows(e.Uri)) { e.Cancel=true; info.Text="此登录跳转暂不支持。"; return; }
            loading=true; failed=false;
            Text = "DeadLine  ·  " + new Uri(e.Uri).Host;
            if (!busy) info.Text="正在载入官网，请稍候…";
        };
        Core.NavigationCompleted += (_,e) => {
            if (e.WebErrorStatus == CoreWebView2WebErrorStatus.OperationCanceled) return;
            loading=false; failed=!e.IsSuccess;
            if (!busy) info.Text=failed ? "无法连接，请点刷新。" : "在 " + site.Hint + " 页面加载完成后，点「同步投稿」。";
        };
        if (mode == "clear") {
            await Core.Profile.ClearBrowsingDataAsync();
            if (id == "elsevier") File.Delete(Path.Combine(root, "elsevier-links.bin"));
            return true;
        }
        if (mode == "refresh") return await ReadSubmissions(false);
        sync.Enabled=home.Enabled=reload.Enabled=true;
        Go(site.Login == "" ? site.Home : site.Login);
        return await done.Task;
    }
    async Task Wait(int delay = 500) {
        await Task.Delay(delay);
        if (IsDisposed || done.Task.IsCompleted) throw new UserIssue("cancel");
        if (DateTime.UtcNow > until) throw new UserIssue("timeout");
        if (!available()) throw new UserIssue("paused");
        if (failed) throw new UserIssue("network");
    }

    // Return only stable, parsed snapshots from approved author views.
    async Task<JsonElement> Read(string? lastPage = null) {
        string previous = "";
        int redirects = 0, stable = 0;
        for (int n=0; n<150; n++) {
            await Wait();
            if (loading) continue;
            if (!site.Allows(Core.Source, true)) {
                if (++redirects > (Visible ? 5 : 32)) throw new UserIssue("login");
                continue;
            }
            string url = Core.Source;
            if (site.Reader == "OpenReview") {
                string slot = "__deadline" + Guid.NewGuid().ToString("N");
                await Core.ExecuteScriptAsync("(\n"+script+"\n).then(v=>window."+slot+"=v,()=>window."+slot+"='network'); void 0");
                while (true) {
                    await Wait();
                    if (loading || Core.Source != url) throw new UserIssue("login");
                    var answer = JsonSerializer.Deserialize<string>(await Core.ExecuteScriptAsync("window."+slot));
                    if (answer == null) continue;
                    await Core.ExecuteScriptAsync("delete window."+slot);
                    if (answer is "login" or "verify" or "limit" or "network" or "partial") throw new UserIssue(answer);
                    return JsonSerializer.Deserialize<JsonElement>(answer);
                }
            }
            string command = site.Reader == "IEEE" ? "(\n"+script+"\n)()" : script;
            string? text = JsonSerializer.Deserialize<string>(await Core.ExecuteScriptAsync(command));
            if (loading || Core.Source != url || string.IsNullOrEmpty(text)) continue;
            if (text == "rate-limited") throw new UserIssue("limit");
            if (text == "incomplete") throw new UserIssue("partial");
            if (text != previous) { previous=text; stable=0; continue; }
            if (++stable < 2) continue;
            var result = JsonSerializer.Deserialize<JsonElement>(text);
            if (site.Reader == "IEEE") {
                if (result.GetProperty("cards").GetArrayLength()==0 && !result.GetProperty("empty").GetBoolean()) continue;
                if (Codes(result) == lastPage) continue;
            }
            if (site.Reader == "CMT") {
                string? kind = result.GetProperty("kind").GetString();
                if (kind == "wait") continue;
                if (kind == "partial") throw new UserIssue("partial");
                if (kind is not ("list" or "empty" or "emptyAuthor" or "author")) throw new UserIssue("login");
            }
            if (site.Reader == "Elsevier" && !result.TryGetProperty("paper", out _))
                throw new UserIssue(result.TryGetProperty("verification",out _) ? "verify" : "network");
            return result;
        }
        throw new UserIssue("timeout");
    }
    static string Codes(JsonElement page) => JsonSerializer.Serialize(page.GetProperty("cards").EnumerateArray()
        .Select(c => c.GetProperty("code").GetString()).ToArray());

    async Task<object> ReadSubmissions(bool interactive) {
        until = DateTime.UtcNow.AddSeconds(130);
        var pages = new List<JsonElement>();
        bool partial = false;
        if (site.Reader == "Elsevier") {
            var links = JsonSerializer.Deserialize<Dictionary<string,string>>(Vault.Read(root, "elsevier-links") ?? "{}")!;
            const string valid = @"^[A-Za-z0-9_-]{1,160}\z";
            if (interactive) {
                var page = await Read();
                if (!site.Allows(Core.Source,true)) throw new UserIssue("verify");
                var ids = System.Web.HttpUtility.ParseQueryString(new Uri(Core.Source).Query).GetValues("id");
                if (ids?.Length != 1 || !Regex.IsMatch(ids[0], valid)) throw new UserIssue("verify");
                var number = page.GetProperty("paper").GetProperty("number").GetString();
                if (string.IsNullOrWhiteSpace(number)) throw new UserIssue("partial");
                links[number] = ids[0];
                Vault.Write(root,"elsevier-links",JsonSerializer.Serialize(links));
                pages.Add(page);
            } else {
                foreach (var (number,token) in links) {
                    if (!Regex.IsMatch(token,valid)) throw new UserIssue("verify");
                    Go("https://webapps.elsevier.cn"+Portal.ResultPath+"?id="+token);
                    try {
                        var page = await Read();
                        if (page.GetProperty("paper").GetProperty("number").GetString()!=number) throw new UserIssue("verify");
                        pages.Add(page);
                    } catch (UserIssue e) when (pages.Count>0 && e.Message!="cancel") { partial=true; break; }
                }
                if (pages.Count==0) throw new UserIssue("login");
            }
            return new { pages, partial };
        }
        if (!interactive) Go(site.Home);
        var first = await Read();
        if (site.Reader == "IEEE") {
            var seen = new HashSet<string>();
            var page = first;
            while (true) {
                string codes = Codes(page);
                if (!seen.Add(codes)) { partial=true; break; }
                pages.Add(page);
                partial |= page.GetProperty("incomplete").GetBoolean();
                if (!page.GetProperty("next").GetBoolean()) break;
                if (seen.Count>=50 || !site.Allows(Core.Source,true) ||
                    await Core.ExecuteScriptAsync("(\n"+script+"\n)("+codes+")")!="true") { partial=true; break; }
                page = await Read(codes);
            }
        } else if (site.Reader == "CMT" && first.GetProperty("kind").GetString()=="list") {
            var sites = first.GetProperty("sites");
            partial = sites.GetArrayLength()>25 || first.GetProperty("partial").GetBoolean();
            foreach (var item in sites.EnumerateArray().Take(25)) {
                string slug = item.GetString() ?? "";
                if (!Regex.IsMatch(slug,@"^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,99}\z") ||
                    Regex.IsMatch(slug, "^(user|home|help|admin|submission|api|docs|account|conference|conferences)$", RegexOptions.IgnoreCase)) {
                    partial=true; continue;
                }
                Go(site.Home + slug + "/");
                try {
                    var page = await Read();
                    if (!page.TryGetProperty("site",out var actual) || actual.GetString()!=slug) { partial=true; continue; }
                    pages.Add(page);
                } catch (UserIssue e) when (e.Message is "login" or "partial") { partial=true; }
            }
            if (pages.Count==0) throw new UserIssue("partial");
        } else pages.Add(first);
        return new { pages, partial };
    }
}
