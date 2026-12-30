using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Microsoft.Win32;

using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace DeadLine;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        if (args.FirstOrDefault() == "--finish-release") {
            try {
                ReleaseUpdate.Finish(args, message => MessageBox.Show(message,"DeadLine"));
                return 0;
            } catch { return 1; } // the parent reports preflight failures
        }
        bool smoke = args.Contains("--smoke-test");
        // Retain the original mutex name so an older process cannot write to the same profile.
        using var single = new Mutex(true, @"Local\DeadLine.Windows.Preview" + (smoke ? ".Test" : ""), out bool first);
        if (!first) {
            try { EventWaitHandle.OpenExisting(@"Local\DeadLine.Open").Set(); } catch { }
            return 0;
        }

        try {
            string[] essentials = ["web/index.html","web/model.js","web/tracking.js","web/ui.js","web/app.js","web/style.css","native/WebView2Loader.dll"];
            if (essentials.Concat(Portal.Sites.Values.Select(s => "readers/" + s.Reader + ".js"))
                    .Any(file => !File.Exists(Path.Combine(AppContext.BaseDirectory, file)))) {
                if (!smoke) MessageBox.Show("请先完整解压 DeadLine 压缩包，保留所有文件夹，再打开 DeadLine.exe。", "DeadLine");
                return 5;
            }
            CoreWebView2Environment.SetLoaderDllFolderPath(Path.Combine(AppContext.BaseDirectory, "native"));
            CoreWebView2Environment.GetAvailableBrowserVersionString();
            using var app = new Desktop(args.Contains("--tray"), smoke);
            Application.Run(app);
            return app.Result;
        } catch (Exception e) {
            if (!smoke) MessageBox.Show(e is WebView2RuntimeNotFoundException
                ? "请安装 Microsoft Edge WebView2 Runtime 后重试。\nInstall Microsoft Edge WebView2 Runtime and try again."
                : "DeadLine 无法启动，请检查本地资料目录和安装目录。\nCannot start DeadLine. " + e.GetType().Name, "DeadLine");
            return 1;
        }
    }
}

internal sealed class Desktop : Form
{
    const string Origin = "https://app.deadline.test/index.html";
    readonly WebView2 view = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.FromArgb(246,248,247) };
    readonly NotifyIcon tray = new();
    readonly System.Windows.Forms.Timer tick = new() { Interval = 15000 };
    readonly System.Windows.Forms.Timer dismissal = new() { Interval = 140 };
    readonly EventWaitHandle activation;
    readonly RegisteredWaitHandle activationWatch;
    readonly string root;
    readonly bool smoke;
    bool allowQuit, suspended, locked, ready, startingHidden;
    bool updating;
    ReleaseUpdate? pendingUpdate;
    protected override bool ShowWithoutActivation => startingHidden;
    string? target;
    readonly PortalService portals;
    public int Result { get; private set; }

    [DllImport("wtsapi32.dll")] static extern bool WTSRegisterSessionNotification(IntPtr handle, int flags);
    [DllImport("wtsapi32.dll")] static extern bool WTSUnRegisterSessionNotification(IntPtr handle);
    [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);

    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr handle, uint flags);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr handle, int attribute, ref int value, int size);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr handle);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(Point point, uint flags);
    [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr monitor, int type, out uint x, out uint y);

    protected override CreateParams CreateParams {
        get {
            var cp = base.CreateParams;
            cp.ExStyle |= 0x80; // WS_EX_TOOLWINDOW: no separate Alt+Tab entry
            cp.ClassStyle |= 0x20000; // CS_DROPSHADOW
            return cp;
        }
    }

    bool Available() {
        if (locked || suspended) return false;
        var handle = OpenInputDesktop(0, false, 0x0001);
        if (handle == IntPtr.Zero) return false;
        CloseDesktop(handle);
        return true;
    }

    public Desktop(bool hidden, bool smoke)
    {
        this.smoke = smoke;
        startingHidden = hidden || smoke;
        Result = smoke ? 2 : 0;
        root = smoke ? Path.Combine(Path.GetTempPath(), "DeadLine-" + Guid.NewGuid().ToString("N"))
            : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "DeadLine");
        Directory.CreateDirectory(root);
        portals = new(root, this, Available);
        Text = "DeadLine";
        using (var iconData = typeof(Desktop).Assembly.GetManifestResourceStream("DeadLine.ico")!)
        using (var original = new Icon(iconData,32,32)) Icon = (Icon)original.Clone();
        StartPosition = FormStartPosition.Manual;
        AutoScaleMode = AutoScaleMode.None;
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        MaximizeBox = MinimizeBox = false;
        ClientSize = new(408, 568);
        BackColor = Color.FromArgb(151, 165, 157);
        Padding = new Padding(1);
        // Wait for the icon's mouse-up before dismissing. Otherwise a second click
        // would first blur the window, then inadvertently open it again.
        Deactivate += (_,_) => { if (!smoke && Visible) dismissal.Start(); };
        Activated += (_,_) => dismissal.Stop();
        dismissal.Tick += (_,_) => {
            if (MouseButtons != MouseButtons.None) return;
            dismissal.Stop();
            if (!Visible || !Enabled || allowQuit) return;
            var focus = GetForegroundWindow();
            if (focus != Handle && GetAncestor(focus, 3) != Handle) Hide();
        };
        Controls.Add(view);
        tray.Icon = Icon;
        tray.Text = "DeadLine";
        var menu = new ContextMenuStrip();
        menu.Items.Add("打开 DeadLine  /  Open", null, (_,_) => Reveal());
        menu.Items.Add("设置  /  Settings", null, (_,_) => Reveal("settings"));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("退出  /  Quit", null, (_,_) => Quit());
        tray.ContextMenuStrip = menu;
        tray.MouseClick += (_, e) => {
            if (e.Button != MouseButtons.Left) return;
            dismissal.Stop();
            if (Visible) Hide(); else Reveal(atIcon:true);
        };
        tray.BalloonTipClicked += (_,_) => Reveal(target);
        tray.Visible = !smoke;
        activation = new(false, EventResetMode.AutoReset, @"Local\DeadLine.Open" + (smoke ? ".Test" : ""));
        activationWatch = ThreadPool.RegisterWaitForSingleObject(activation, (_,_) => {
            if (IsHandleCreated && !IsDisposed) BeginInvoke(() => Reveal());
        }, null, Timeout.Infinite, false);
        tick.Tick += (_,_) => Pulse();
        Load += (_,_) => {
            if (!hidden && !smoke) PositionPanel(false);
            int round = 2; // Windows 11 DWM window corner preference
            DwmSetWindowAttribute(Handle, 33, ref round, sizeof(int));
            WTSRegisterSessionNotification(Handle, 0);
        };
        if (hidden || smoke) { Location = new Point(-32000,-32000); }
        Shown += async (_,_) => {
            if (hidden || smoke) Hide();
            startingHidden = false;
            _ = CheckStartup();
            try {
                var environment = await CoreWebView2Environment.CreateAsync(null, Path.Combine(root, "Shell"));
                await view.EnsureCoreWebView2Async(environment);
                var core = view.CoreWebView2;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.AreHostObjectsAllowed = false;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.Settings.IsStatusBarEnabled = false;
                core.Settings.IsZoomControlEnabled = false;
                core.SetVirtualHostNameToFolderMapping("app.deadline.test", Path.Combine(AppContext.BaseDirectory, "web"),
                    CoreWebView2HostResourceAccessKind.Deny);
                core.NavigationStarting += (_,e) => { if (e.Uri != Origin) e.Cancel = true; };
                core.NewWindowRequested += (_,e) => e.Handled = true;
                core.PermissionRequested += (_,e) => e.State = CoreWebView2PermissionState.Deny;
                core.DownloadStarting += (_,e) => e.Cancel = true;
                core.WebMessageReceived += Receive;
                core.Navigate(Origin);
                tick.Start();
            } catch (Exception ex) {
                Result = 3;
                if (!smoke) MessageBox.Show("无法载入窗口 / Window could not load. " + ex.GetType().Name, Text);
                Quit();
            }
        };
    }

    async Task CheckStartup() {
        await Task.Delay(45000);
        if (IsDisposed || ready || allowQuit) return;
        Result = 2;
        if (!smoke) MessageBox.Show("本地窗口启动超时，请确认压缩包已完整解压、WebView2 可用。", Text);
        Quit();
    }
    void PositionPanel(bool atIcon) {
        // Use the clicked notification area's own monitor, including negative desktop coordinates.
        var cursor = Cursor.Position;
        var screen = atIcon ? Screen.FromPoint(cursor) : Screen.PrimaryScreen ?? Screen.FromPoint(cursor);
        var area = screen.WorkingArea;
        var monitor = MonitorFromPoint(new Point(area.Left+1,area.Top+1), 2);
        double scale = (GetDpiForMonitor(monitor,0,out uint dpi,out _) == 0 ? dpi : GetDpiForWindow(Handle)) / 96.0;
        Bounds = PanelPlacement.Bounds(area, cursor, scale, atIcon);
    }
    void Reveal(string? section = null, bool atIcon = false) {
        dismissal.Stop();
        if (!Visible) { PositionPanel(atIcon); Show(); }
        WindowState = FormWindowState.Normal;
        Activate();
        if (section != null) {
            if (ready) Post(new { type = "open", section });
            else target = section;
        }
        Pulse();
    }
    void Quit() { allowQuit = true; Close(); }
    protected override void OnFormClosing(FormClosingEventArgs e) {
        if (e.CloseReason == CloseReason.UserClosing && !allowQuit) { e.Cancel = true; Hide(); return; }
        WTSUnRegisterSessionNotification(Handle);
        dismissal.Stop();
        tick.Stop();
        activationWatch.Unregister(null);
        activation.Dispose();
        tray.Visible = false;
        tray.Dispose();
        portals.Dispose();
        base.OnFormClosing(e);
    }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x02B1) {
            if ((int)m.WParam is 2 or 4 or 6 or 7) locked = true;
            if ((int)m.WParam is 1 or 3 or 5 or 8) { locked = false; Pulse(); }
        } else if (m.Msg == 0x0218) {
            if ((int)m.WParam == 4) suspended = true;
            if ((int)m.WParam is 7 or 18) { suspended = false; Pulse(); }
        }
        base.WndProc(ref m);
    }
    void Pulse() { if (ready && Result == 0 && !smoke && Available()) Post(new { type = "tick" }); }
    void Post(object message) {
        if (allowQuit || IsDisposed || view.IsDisposed || view.CoreWebView2?.Source != Origin) return;
        view.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(message));
    }

    static bool AutoRun(bool? enabled = null) {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", enabled != null);
        if (key == null) return false;
        string line = "\"" + Application.ExecutablePath + "\" --tray";
        if (enabled == true) key.SetValue("DeadLine", line);
        if (enabled == false) key.DeleteValue("DeadLine", false);
        return string.Equals(key.GetValue("DeadLine") as string, line, StringComparison.OrdinalIgnoreCase);
    }

    async void Receive(object? sender, CoreWebView2WebMessageReceivedEventArgs e) {
        if (e.Source != Origin || view.CoreWebView2.Source != Origin) return;
        int id = -1;
        try {
            using var doc = JsonDocument.Parse(e.WebMessageAsJson);
            var message = doc.RootElement;
            id = message.GetProperty("id").GetInt32();
            string op = message.GetProperty("op").GetString()!;
            var data = message.GetProperty("data");
            object? value = null;
            if (smoke && op is not ("init" or "ready" or "save" or "fail")) throw new UserIssue("offline");
            switch (op) {
                case "init":
                    value = new { version = ProductInfo.Version, state = Vault.Read(root, "state"), startup = !smoke && AutoRun(), smoke };
                    break;
                case "ready":
                    ready = true;
                    if (!smoke && Environment.GetCommandLineArgs() is [_, "--cleanup-release", var releaseId])
                        _ = ReleaseUpdate.ConfirmStarted(releaseId);
                    if (target != null) Post(new { type = "open", section=target });
                    if (smoke) {
                        Result = data.GetBoolean() && Vault.Read(root, "state") != null ? 0 : 4;
                        BeginInvoke(Quit);
                    } else Pulse();
                    break;
                case "fail":
                    Result = 4;
                    if (smoke) Quit();
                    else { ready=true; Reveal(); }
                    break;
                case "save": Vault.Write(root, "state", data.GetRawText()); break;
                case "startup": value = AutoRun(data.GetBoolean()); break;
                case "checkUpdate":
                    if (updating || !Visible || !Available()) throw new UserIssue("busy");
                    pendingUpdate = null;
                    updating = true;
                    try {
                        pendingUpdate = await ReleaseUpdate.Check();
                        value = new { status = pendingUpdate == null ? "current" :
                            pendingUpdate.Digest == null ? "manual" : "available", tag = pendingUpdate?.Tag };
                    } finally { updating=false; }
                    break;
                case "openRelease":
                    if (!Visible || pendingUpdate == null) throw new UserIssue("unsupported");
                    System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(pendingUpdate.Page) { UseShellExecute=true });
                    break;
                case "installUpdate":
                    if (updating || !Visible || !Available() || pendingUpdate?.Digest == null ||
                        data.GetString() != pendingUpdate.Tag) throw new UserIssue("busy");
                    updating=true;
                    try {
                        var confirm = MessageBox.Show(this,
                            $"将从 GitHub Releases 下载 DeadLine {pendingUpdate.Tag}，更新后自动重启。本机记录会保留。\n\n现在更新吗？",
                            "更新 DeadLine", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2);
                        if (confirm == DialogResult.Yes) {
                            await pendingUpdate.StartInstall();
                            BeginInvoke(Quit);
                            return;
                        }
                        value=false;
                    } finally { updating=false; }
                    break;
                case "feed":
                    if (!Available()) throw new UserIssue("paused");
                    value = await PublicFeed.Read(data.GetString()!);
                    break;
                case "portal":
                    if (!Available()) throw new UserIssue("paused");
                    bool login = data.GetProperty("mode").GetString() == "login";
                    try { value = await portals.Run(data); }
                    finally { if (login && !allowQuit && !IsDisposed) Reveal("papers"); }
                    break;
                case "notify":
                    if (!Available()) { value = false; break; }
                    target = data.GetProperty("section").GetString();
                    tray.ShowBalloonTip(8000, data.GetProperty("title").GetString()!, data.GetProperty("body").GetString()!, ToolTipIcon.Info);
                    value = true;
                    break;
                case "export":
                    using (var save = new SaveFileDialog { Filter="DeadLine (*.json)|*.json", FileName="DeadLine-backup.json" }) {
                        if (save.ShowDialog(this) == DialogResult.OK) { File.WriteAllText(save.FileName, data.GetRawText()); value = true; }
                    }
                    break;
                case "import":
                    using (var open = new OpenFileDialog { Filter="DeadLine (*.json)|*.json" }) {
                        if (open.ShowDialog(this) == DialogResult.OK && new FileInfo(open.FileName).Length < 5_000_000)
                            value = File.ReadAllText(open.FileName);
                    }
                    break;
                case "hide": Hide(); break;
                case "quit": BeginInvoke(Quit); return;
                default: throw new UserIssue("unsupported");
            }
            Post(new { id, value });
        } catch (Exception ex) {
            string error = ex switch {
                UserIssue known => known.Message,
                IOException or UnauthorizedAccessException or CryptographicException => "storage",
                TaskCanceledException => "timeout",
                _ => "network"
            };
            Post(new { id, error });
        }
    }
}

// Per-user Windows data protection. The original file survives a failed write.
internal static class Vault
{
    public static string? Read(string root, string name) {
        string path = Path.Combine(root, name + ".bin");
        if (!File.Exists(path)) return null;
        return Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(path), null, DataProtectionScope.CurrentUser));
    }
    public static void Write(string root, string name, string json) {
        var path = Path.Combine(root, name + ".bin");
        var bytes = ProtectedData.Protect(Encoding.UTF8.GetBytes(json), null, DataProtectionScope.CurrentUser);
        var tmp = path + ".new";
        using (var stream = File.Create(tmp)) { stream.Write(bytes); stream.Flush(true); }
        File.Move(tmp, path, true);
    }
}

