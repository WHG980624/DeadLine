using System.Drawing;
using System.Text.Json;

namespace DeadLine;

internal static class ProductInfo {
    internal static readonly string Version = typeof(ProductInfo).Assembly.GetName().Version!.ToString(3);
}

internal static class PanelPlacement {
    internal static Rectangle Bounds(Rectangle area, Point cursor, double scale, bool atIcon) {
        int gap = (int)Math.Round(8 * scale);
        int width = Math.Min((int)Math.Round(408 * scale), area.Width - 2 * gap);
        int height = Math.Min((int)Math.Round(568 * scale), area.Height - 2 * gap);
        int x = area.Right - width - gap;
        int y = area.Bottom - height - gap;
        if (atIcon) {
            if (cursor.X < area.Left || cursor.X >= area.Right) {
                x = cursor.X < area.Left ? area.Left + gap : x;
                y = Math.Clamp(cursor.Y-height/2, area.Top+gap, area.Bottom-height-gap);
            } else {
                x = Math.Clamp(cursor.X-width/2, area.Left+gap, area.Right-width-gap);
                if (cursor.Y < area.Top) y = area.Top+gap;
            }
        }
        return new Rectangle(x,y,width,height);
    }
}

internal sealed class UserIssue(string why) : Exception(why);

internal sealed record Portal(string Home, string Reader, string Hint, string Login = "", params string[] Other)
{
    internal static readonly Dictionary<string,Portal> Sites = new() {
        ["openreview"] = new("https://openreview.net/tasks", "OpenReview", "Tasks",
            "https://openreview.net/login?redirect=%2Ftasks"),
        ["ieee"] = new("https://publishingportal.ieee.org/app/dashboard", "IEEE", "My Manuscripts",
            "https://publishingportal.ieee.org/app/login", "services10.ieee.org", "www.ieee.org",
            "ieee.org", "usermanagement.chronoshub.tech", "account.ieee.org"),
        ["cmt"] = new("https://cmt3.research.microsoft.com/", "CMT", "My Conferences / Author Console"),
        ["elsevier"] = new("https://webapps.elsevier.cn/st-wechat/manuscript-query", "Elsevier", "稿件查询结果"),
        ["springer"] = new("https://link.springernature.com/home/", "Springer", "Your research → Submitted",
            "", "my-profile.springernature.com", "idp.springernature.com", "orcid.org"),
        ["taylor"] = new("https://rp.tandfonline.com/dashboard/", "Publishers", "Author Dashboard", "",
            "accounts.taylorfrancis.com","orcid.org","api.taylorfrancis.com","new-api.taylorfrancis.com"),
        ["wiley"] = new("https://authors.wiley.com/dashboard", "Publishers", "My dashboard", "",
            "wiley.scienceconnect.io","orcid.org")
    };
    internal const string ResultPath = "/st-wechat/manuscript-status";
    public bool Allows(string? value, bool author = false) {
        if (!Uri.TryCreate(value, UriKind.Absolute, out var uri) || uri.Scheme != "https" ||
            uri.Port != 443 || uri.UserInfo.Length != 0) return false;
        var home = new Uri(Home);
        string path = uri.AbsolutePath.TrimEnd('/');
        if (uri.Host != home.Host) {
            if (!Other.Contains(uri.Host)) return false;
            if (author) return uri.Host == "my-profile.springernature.com" && path is "" or "/home" or "/research" or "/your-research";
            if (uri.Host == "api.taylorfrancis.com") return path.StartsWith("/v2/auth/user/auth/");
            if (uri.Host == "new-api.taylorfrancis.com") return path is "/user-auth/authorize" or "/user-auth/callback" || path.StartsWith("/user-auth/callback/");
            return true;
        }
        if (Reader == "Elsevier") return path == ResultPath || !author && path == home.AbsolutePath;
        if (!author) return true;
        if (Reader == "CMT") return !(path + "/").StartsWith("/user/", StringComparison.OrdinalIgnoreCase);
        return path == home.AbsolutePath.TrimEnd('/');
    }
}

internal static class PublicFeed
{
    static readonly HttpClient client = new(new HttpClientHandler {
        UseCookies = false, AllowAutoRedirect = false,
        AutomaticDecompression = System.Net.DecompressionMethods.All
    }) { Timeout = TimeSpan.FromSeconds(22), MaxResponseContentBufferSize = 6_000_000 };

    public static async Task<object> Read(string key) {
        var url = key switch {
            "conf" => "https://ccfddl.com/conference/initial.json",
            "codex" => "https://codex-resets.com/api/v1/status",
            "codexHistory" => "https://codex-resets.com/api/v1/resets?limit=10",
            "agy" => "https://agyreset.com/openapi/v1/status",
            "agyHistory" => "https://agyreset.com/openapi/v1/records?kind=reset_completed&pageSize=10",
            "claude" => "https://claude-resets.com/api/resets?provider=claude",
            _ => throw new UserIssue("unsupported")
        };
        using var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.Add("Accept", "application/json");
        request.Headers.UserAgent.ParseAdd($"DeadLine/{ProductInfo.Version} (Windows; public calendars and reset notices)");
        using var response = await client.SendAsync(request);
        var retry = response.Headers.RetryAfter;
        if ((int)response.StatusCode is 429 or 503)
            return new { retry = (retry?.Date ?? DateTimeOffset.UtcNow.Add(retry?.Delta ?? TimeSpan.FromMinutes(15))).ToUnixTimeMilliseconds() };
        if (!response.IsSuccessStatusCode) throw new UserIssue("network");
        using var body = JsonDocument.Parse(await response.Content.ReadAsStringAsync());
        return body.RootElement.Clone();
    }
}
