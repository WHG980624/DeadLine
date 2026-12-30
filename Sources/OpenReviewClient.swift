import Foundation
import WebKit

struct ReviewSnapshot {
  let profile: String
  var papers: [ReviewPaper]
  var tasksVerified = true
  var incomplete = false
  // Adding a single result must not make other journals/conferences look stale.
  var incremental = false
}

@MainActor
enum OpenReviewAPI {
  typealias Object = OpenReviewParser.Object
  typealias Request = (String, [String: String]) async throws -> Object

  // The account is determined by the official session, never a name typed in a search box.
  static func load(expected: String?, now: Date, request: Request) async throws -> ReviewSnapshot {
    let identity = try await request("refreshToken", [:])
    guard let profile = identity["profile"] as? String, profile.hasPrefix("~"), profile.count > 1 else {
      throw OpenReviewIssue.signIn
    }
    if let expected, expected != profile { throw OpenReviewIssue.differentAccount }

    func pages(_ path: String, _ filter: [String: String], size: Int) async throws -> [Object] {
      var records: [Object] = []
      var ids = Set<String>()
      while true {
        var query = filter
        query["limit"] = String(size)
        query["offset"] = String(records.count)
        let payload = try await request(path, query)
        guard let batch = payload[path] as? [Object] else { throw OpenReviewIssue.malformed }
        for item in batch {
          guard let id = item["id"] as? String, ids.insert(id).inserted else { throw OpenReviewIssue.malformed }
        }
        records += batch
        if let count = payload["count"] as? Int {
          if records.count >= count { break }
          if batch.isEmpty { throw OpenReviewIssue.malformed }
        } else if batch.count < size { break }
        guard records.count < 5000 else { throw OpenReviewIssue.malformed }
      }
      return records
    }

    let notes = try await pages("notes", ["content.authorids": profile, "sort": "cdate:desc", "details": "replies"], size: 20)
    var papers = notes.compactMap { OpenReviewParser.paper($0, profile: profile) }
    var verified = true
    if !papers.isEmpty {
      do {
        // Mirrors OpenReview's own Tasks page. A reviewer deadline must never become an author deadline.
        let tasks = try await pages("invitations", [
          "invitee": "true", "duedate": "true", "type": "note",
          "details": "replytoNote,repliedNotes,repliedEdits"
        ], size: 100)
        OpenReviewParser.applyTasks(tasks, to: &papers, now: now)
      } catch let issue as OpenReviewIssue where issue == .network || issue == .malformed {
        verified = false
      }
    }
    return ReviewSnapshot(profile: profile, papers: papers, tasksVerified: verified)
  }
}

// The website handles authentication and MFA. The app never reads a password, a
// session cookie or a bearer token. All requests stay inside a dedicated WebKit profile.
@MainActor final class SubmissionBrowser: NSObject, WKNavigationDelegate {
  let web: WKWebView
  let identifier: UUID
  let platform: ReviewPlatform
  private var landing: NSKeyValueObservation?
  private var loading: NSKeyValueObservation?
  var onProgress: ((Double?) -> Void)?
  private(set) var pageError: OpenReviewIssue?
  private(set) var invalidated = false
  var onOriginChange: ((String) -> Void)?
  var displayingWebsite: Bool {
    web.window?.isVisible == true || (platform == .ieee && web.window?.isMiniaturized == true)
  }
  private var ieeeChallengeOpen = false
  private var failed = false
  private var signInRequested = false
  var onSignedIn: (() -> Void)?
  var onLoadFailure: (() -> Void)?
  private let world = WKContentWorld.world(name: "DeadLine.Submissions")
  static let origin = "https://openreview.net"

  init(identifier: UUID, platform: ReviewPlatform = .openReview) {
    self.identifier = identifier
    self.platform = platform
    let config = WKWebViewConfiguration()
    config.websiteDataStore = WKWebsiteDataStore(forIdentifier: identifier)
    config.preferences.javaScriptCanOpenWindowsAutomatically = false
    config.preferences.inactiveSchedulingPolicy = .throttle
    web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 780), configuration: config)
    super.init()
    web.navigationDelegate = self
    loading = web.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in
      Task { @MainActor in
        guard let self else { return }
        self.onProgress?(self.web.isLoading ? self.web.estimatedProgress : nil)
      }
    }
    landing = web.observe(\.url, options: [.new]) { [weak self] _, _ in
      Task { @MainActor in self?.didNavigate() }
    }
  }

  static func trusted(_ url: URL?) -> Bool {
    guard let url else { return false }
    return url.scheme == "https" && url.host == "openreview.net" && url.user == nil && url.password == nil
      && (url.port == nil || url.port == 443)
  }

  private func didNavigate() {
    guard let url = web.url, allows(url) else { return }
    onOriginChange?(url.host ?? "")
    guard signInRequested, !web.isLoading else { return }
    // New dashboards can be interactive before the author has chosen a role.
    // Reading begins only on an explicit click on Sync.
    guard !platform.experimental else { return }
    let arrived = platform.isAuthorPage(url)
    if arrived { signInRequested = false; onSignedIn?() }
  }

  func allows(_ url: URL?) -> Bool {
    platform.allowsWebsite(url)
  }

  private var canResumeIEEEChallenge: Bool {
    platform == .ieee && ieeeChallengeOpen && !invalidated && !failed && pageError == nil
      && IEEEPortal.allows(web.url) && !IEEEPortal.isDashboard(web.url)
  }

  // Keep an existing challenge in the same WebView. Starting a new navigation
  // here could invalidate the code that IEEE just sent to the author.
  func resumeIEEEChallenge() -> Bool {
    guard canResumeIEEEChallenge else { return false }
    signInRequested = true
    onOriginChange?(web.url?.host ?? "")
    return true
  }

  func login(verify: Bool = false) {
    failed = false
    signInRequested = true
    if platform.experimental {
      web.load(URLRequest(url: platform.portal, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 55))
      return
    }
    if platform == .ieee {
      ieeeChallengeOpen = false
      web.load(URLRequest(url: IEEEPortal.login, timeoutInterval: 90))
      return
    }
    let route = verify ? "/challenge?redirect=%2Ftasks" : "/login?redirect=%2Ftasks"
    web.load(URLRequest(url: URL(string: Self.origin + route)!, timeoutInterval: 35))
  }

  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    if action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
    if allows(action.request.url) {
      if action.targetFrame == nil {
        decisionHandler(.cancel)
        if action.navigationType == .linkActivated, action.request.httpMethod == "GET" {
          webView.load(action.request)
        } else { onLoadFailure?() }
        return
      }
      decisionHandler(.allow)
    } else {
      decisionHandler(.cancel)
      onLoadFailure?()
    }
  }

  func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
    ieeeChallengeOpen = false
    pageError = nil
    failed = false
    onProgress?(0)
  }

  func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
               decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
    if navigationResponse.isForMainFrame, let response = navigationResponse.response as? HTTPURLResponse {
      if !allows(response.url) { decisionHandler(.cancel); failed = true; onLoadFailure?(); return }
      if response.statusCode == 429 { pageError = .limited }
      if response.statusCode >= 500 { pageError = .network }
    }
    decisionHandler(.allow)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    failed = false
    onProgress?(nil)
    if pageError != nil { onLoadFailure?() } else { didNavigate() }
  }

  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
    webViewFailed(error)
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    webViewFailed(error)
  }

  private func webViewFailed(_ error: Error) {
    if (error as? URLError)?.code != .cancelled { failed = true; onLoadFailure?() }
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed = true; onLoadFailure?() }

  func prepare() async throws {
    if failed || !Self.trusted(web.url) {
      failed = false
      web.load(URLRequest(url: URL(string: Self.origin + "/")!, timeoutInterval: 30))
    }
    for _ in 0..<180 {
      if failed { throw OpenReviewIssue.network }
      if !web.isLoading, Self.trusted(web.url) {
        if web.url?.path == "/challenge" { throw OpenReviewIssue.verify }
        return
      }
      try await Task.sleep(nanoseconds: 200_000_000)
    }
    throw OpenReviewIssue.network
  }

  func fetch(_ path: String, query: [String: String]) async throws -> OpenReviewAPI.Object {
    guard Self.trusted(web.url), ["refreshToken","notes","invitations"].contains(path) else {
      throw OpenReviewIssue.network
    }
    // Keep session renewal wholly inside WebKit and return only the profile identifier.
    let script = """
    if (location.origin !== "https://openreview.net") return {status: 0};
    const endpoint = new URL("https://api2.openreview.net/" + path);
    for (const [k, v] of Object.entries(query)) endpoint.searchParams.set(k, v);
    const session = path === "refreshToken";
    const control = new AbortController();
    const timer = setTimeout(() => control.abort(), 30000);
    try {
      const res = await fetch(endpoint, {
        method: session ? "POST" : "GET", credentials: "include", redirect: "error",
        cache: "no-store", signal: control.signal,
        headers: session ? {"Accept":"application/json","Content-Type":"application/json; charset=UTF-8",
          "X-Source":"DeadLine","X-Url":"https://openreview.net/"} : {"Accept":"application/json"}
      });
      if (!res.ok) return {status: res.status};
      const body = await res.json();
      if (session) return {status: 200, payload: JSON.stringify({profile: body.user?.profile?.id ?? body.user?.profileId ?? body.user?.id ?? ""})};
      return {status: 200, payload: JSON.stringify({[path]: body[path], count: body.count})};
    } finally { clearTimeout(timer); }
    """
    let result = try await web.callAsyncJavaScript(script, arguments: ["path": path, "query": query],
                                                  in: nil, contentWorld: world) as? [String: Any]
    switch result?["status"] as? Int {
    case 200: break
    case 401: throw OpenReviewIssue.signIn
    case 400 where path == "refreshToken": throw OpenReviewIssue.signIn
    case 403: throw OpenReviewIssue.verify
    case 429: throw OpenReviewIssue.limited
    default: throw OpenReviewIssue.network
    }
    guard let text = result?["payload"] as? String, text.utf8.count < 64_000_000,
          let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? OpenReviewAPI.Object
    else { throw OpenReviewIssue.malformed }
    return object
  }

  func sync(expected: String?, now: Date, previous: [ReviewPaper] = []) async throws -> ReviewSnapshot {
    if platform.experimental { return try await readSubmissions(previous: previous, now: now) }
    if platform == .ieee { return try await ieeeSnapshot(now: now) }
    do {
      try await prepare()
      return try await OpenReviewAPI.load(expected: expected, now: now, request: fetch)
    } catch let issue as OpenReviewIssue { throw issue }
    catch { throw OpenReviewIssue.network }
  }

  private func ieeeSnapshot(now: Date) async throws -> ReviewSnapshot {
    // Do not navigate away from a page the author is reading or signing into.
    if displayingWebsite {
      guard IEEEPortal.isDashboard(web.url) else { throw OpenReviewIssue.authorPage }
    } else {
      if canResumeIEEEChallenge { throw OpenReviewIssue.verify }
      failed = false
      pageError = nil
      signInRequested = false
      guard web.load(URLRequest(url: IEEEPortal.dashboard, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 85)) != nil
      else { throw OpenReviewIssue.network }
    }
    return try await readIEEEDashboard(now: now)
  }

  func readIEEEDashboard(now: Date) async throws -> ReviewSnapshot {
    let visible = displayingWebsite
    var previous: IEEEPortal.Page?
    var accumulated = [String: IEEEPortal.Card]()
    var readPages = Set<[String]>()
    var incomplete = false
    var prompt = IEEEPortal.PromptCheck()
    var lastURL: URL?
    var stable = 0
    for tick in 1...160 {
      try await Task.sleep(nanoseconds: 500_000_000)
      try Task.checkCancellation()
      guard !invalidated, visible == displayingWebsite else { throw CancellationError() }
      if let pageError { throw pageError }
      if failed { throw OpenReviewIssue.network }
      if web.isLoading || lastURL != web.url {
        lastURL = web.url
        prompt = IEEEPortal.PromptCheck()
        previous = nil
        stable = 0
      }
      guard !web.isLoading, let url = web.url, IEEEPortal.allows(url) else { continue }
      if visible && !IEEEPortal.isDashboard(url) { throw OpenReviewIssue.authorPage }
      // Allow at least 25 seconds for SSO. An unrecognized page is never
      // evidence of logout. The foreground website belongs to the author.
      if !visible, tick >= 50, previous == nil {
        let signal = try? await web.callAsyncJavaScript(IEEEPortal.visiblePrompt, arguments: [:], in: nil, contentWorld: world)
        guard !web.isLoading, web.url == url, !displayingWebsite, !invalidated else {
          prompt = IEEEPortal.PromptCheck()
          continue
        }
        if let issue = prompt.observe((signal as? String).flatMap(IEEEPortal.Prompt.init(rawValue:))) {
          ieeeChallengeOpen = issue == .verify
          throw issue
        }
      }
      guard IEEEPortal.isDashboard(url) else { continue }
      let value = try? await web.callAsyncJavaScript(IEEEPortal.readPage, arguments: [:], in: nil, contentWorld: world)
      guard !invalidated, visible == displayingWebsite else { throw CancellationError() }
      guard !web.isLoading, web.url == url, let json = value as? String, json.utf8.count < 4_000_000,
            let page = try? JSONDecoder().decode(IEEEPortal.Page.self, from: Data(json.utf8)) else {
        previous = nil; stable = 0; continue
      }
      if page != previous { previous = page; stable = 0; continue }
      stable += 1
      guard stable >= (page.empty ? 6 : 3) else { continue }
      let identifiers = page.cards.map(\.code)
      if readPages.contains(identifiers) {
        if stable > 18 { throw OpenReviewIssue.authorPage }
        continue
      }
      readPages.insert(identifiers)
      incomplete = incomplete || page.incomplete
      for item in page.cards { accumulated[item.code] = item }
      if page.next && readPages.count < 20 && !page.cards.isEmpty {
        let next = try? await web.callAsyncJavaScript(IEEEPortal.readPage, arguments: ["advanceFrom": identifiers],
                                                      in: nil, contentWorld: world)
        if next as? Bool == true { previous = nil; stable = 0; continue }
      }
      let papers = try IEEEPortal.papers(Array(accumulated.values), at: now)
      return ReviewSnapshot(profile: "ieee:" + identifier.uuidString, papers: papers,
                            incomplete: incomplete || page.next)
    }
    if !web.isLoading && IEEEPortal.isDashboard(web.url) { throw OpenReviewIssue.authorPage }
    throw OpenReviewIssue.network
  }

  func clear() async {
    invalidated = true
    landing = nil
    loading = nil
    signInRequested = false
    web.stopLoading()
    web.navigationDelegate = nil
    let store = web.configuration.websiteDataStore
    await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
  }
}

private extension SubmissionBrowser {
  func readSubmissions(previous: [ReviewPaper], now: Date) async throws -> ReviewSnapshot {
    let script = try platform.readScript()
    let profile = platform.key + ":" + identifier.uuidString
    let visible = displayingWebsite
    let end = Date().addingTimeInterval(100)
    func papers(_ page: SubmissionPortal.Page) throws -> [ReviewPaper] {
      guard let rows = page.rows else { throw OpenReviewIssue.authorPage }
      return try rows.map { try $0.paper(platform, at: now) }
    }

    if platform == .elsevier {
      if visible {
        let page = try await readPortal(script, navigateTo: nil, end: end)
        guard var paper = try papers(page).first, let id = SubmissionPortal.resultID(web.url),
              !invalidated else { throw OpenReviewIssue.authorPage }
        if let prior = previous.first(where: { $0.id == paper.id }) { paper.route = prior.route }
        try ManuscriptLinks.save(session: identifier, route: paper.route, result: id)
        return ReviewSnapshot(profile: profile, papers: [paper], incremental: true)
      }
      let links = try ManuscriptLinks.load(session: identifier)
      var results = [ReviewPaper]()
      var failure: OpenReviewIssue?
      for saved in previous {
        guard !invalidated, !displayingWebsite else { throw OpenReviewIssue.network }
        guard let key = links[saved.route.uuidString], let url = SubmissionPortal.resultURL(key) else {
          failure = .signIn
          continue
        }
        do {
          let page = try await readPortal(script, navigateTo: url, end: end)
          guard let verified = try papers(page).first, verified.id == saved.id else { throw OpenReviewIssue.authorPage }
          results.append(verified)
        } catch let issue as OpenReviewIssue {
          if [.verify, .signIn, .limited].contains(issue) { throw issue }
          failure = issue
        }
      }
      guard !results.isEmpty else { throw failure ?? OpenReviewIssue.signIn }
      return ReviewSnapshot(profile: profile, papers: results, incomplete: failure != nil)
    }

    let page = try await readPortal(script, navigateTo: visible ? nil : platform.portal, end: end)
    if platform == .cmt, let sites = page.sites {
      // Keep the visible browser on My Conferences. Visit author consoles in a
      // second view which shares only this platform's website data store.
      let reader = visible ? SubmissionBrowser(identifier: identifier, platform: .cmt) : self
      var loaded = [ReviewPaper]()
      var completed = 0
      var partial = page.partial == true
      let unique = sites.reduce(into: [String]()) { result, site in
        if !result.contains(where: { $0.lowercased() == site.lowercased() }) { result.append(site) }
      }
      for site in unique.prefix(25) {
        guard !invalidated, Date() < end, let url = SubmissionPortal.conference(site) else { break }
        do {
          let conference = try await reader.readPortal(script, navigateTo: url, end: end)
          guard conference.site?.lowercased() == site.lowercased() else { partial = true; continue }
          loaded += try papers(conference)
          completed += 1
        } catch let issue as OpenReviewIssue {
          if [.verify, .signIn, .limited].contains(issue) { throw issue }
          partial = true
        }
      }
      guard completed > 0 else { throw OpenReviewIssue.authorPage }
      return ReviewSnapshot(profile: profile, papers: loaded, incomplete: partial || completed < unique.count)
    }
    return ReviewSnapshot(profile: profile, papers: try papers(page),
                          incremental: platform == .cmt && page.site != nil)
  }

  func readPortal(_ script: String, navigateTo url: URL?, end: Date) async throws -> SubmissionPortal.Page {
    if let url {
      guard allows(url), !displayingWebsite else { throw OpenReviewIssue.authorPage }
      signInRequested = false
      failed = false
      pageError = nil
      guard web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 36)) != nil
      else { throw OpenReviewIssue.network }
    } else if !platform.isAuthorPage(web.url) {
      throw OpenReviewIssue.authorPage
    }

    var last: SubmissionPortal.Page?
    var count = 0, away = 0, ready = 0
    let deadline = min(end, Date().addingTimeInterval(45))
    while Date() < deadline {
      try await Task.sleep(nanoseconds: 450_000_000)
      try Task.checkCancellation()
      guard !invalidated, !failed else { throw OpenReviewIssue.network }
      if let pageError { throw pageError }
      guard !web.isLoading, let current = web.url else { continue }
      guard platform.isAuthorPage(current) else {
        away += 1
        if away >= 8 { throw url == nil ? OpenReviewIssue.authorPage : OpenReviewIssue.signIn }
        continue
      }
      away = 0
      if let url, platform == .elsevier,
         SubmissionPortal.resultID(url) != SubmissionPortal.resultID(current) { throw OpenReviewIssue.verify }
      // Identify an expired session or a human check without inspecting any field values.
      let state = try? await web.callAsyncJavaScript(#"""
      const visible = e => e.getClientRects().length && getComputedStyle(e).visibility !== "hidden";
      const active = q => [...document.querySelectorAll(q)].some(visible);
      if (active('input[autocomplete="one-time-code"],iframe[title*="challenge" i]')) return 'verify';
      if (active('input[type=password]')) return 'login';
      if (location.hostname.includes('springernature.com') &&
          !active('[data-manuscript-id],#submitted,[role="tab"]') &&
          [...document.querySelectorAll('a,button')].some(a=>visible(a)&&/^(sign in|log in)( to springer nature)?$/i.test(a.innerText.trim()))) return 'login';
      return 'ready';
      """#, arguments: [:], in: nil, contentWorld: world)
      if state as? String == "verify" { throw OpenReviewIssue.verify }
      if state as? String == "login" { throw OpenReviewIssue.signIn }
      let response = try? await web.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: world)
      guard !web.isLoading, web.url == current, let raw = response as? String else { last = nil; continue }
      ready += 1
      if platform == .cmt, raw.contains(#""kind":"selectMine""#), url != nil {
        _ = try? await web.callAsyncJavaScript(#"""
        if (location.origin !== 'https://cmt3.research.microsoft.com' || window.__deadlineMine) return;
        const tab = [...document.querySelectorAll('a,button,[role=tab]')].find(el =>
          el.getClientRects().length && /^My Conferences\b/i.test(el.innerText.trim()) &&
          (!el.form || el.type==='button') && (!el.href || new URL(el.href).origin===location.origin));
        if (tab) { window.__deadlineMine=true; tab.click(); }
        """#, arguments: [:], in: nil, contentWorld: world)
        continue
      }
      if let page = try SubmissionPortal.parse(raw, for: platform) {
        count = page == last ? count + 1 : 1
        last = page
        if count >= (page.rows?.isEmpty == true ? 5 : 3) { return page }
      } else {
        count = 0
        last = nil
        if ready > 28 { throw OpenReviewIssue.authorPage }
      }
    }
    throw web.isLoading || failed ? OpenReviewIssue.network : OpenReviewIssue.authorPage
  }
}
