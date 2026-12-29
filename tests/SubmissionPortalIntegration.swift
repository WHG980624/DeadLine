import AppKit
import WebKit
import UserNotifications

// Synthetic author pages in a non-persistent WebKit profile. No sign-in, network, or user cache.
@main @MainActor private enum SubmissionPortalIntegration {
  static func main() async throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 1024, height: 768),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    let web = WKWebView(frame: window.contentView!.bounds, configuration: config)
    window.contentView = web
    defer { window.contentView = nil }
    let resources = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("portals-\(UUID())")
    defer { try? FileManager.default.removeItem(at: temp) }
    func check(_ ok: Bool, _ label: String) throws {
      guard ok else { throw AppError.invalid(label) }
      print("PASS \(label)")
    }
    func read(_ html: String, _ platform: ReviewPlatform, at url: URL? = nil) async throws -> SubmissionPortal.Page? {
      web.loadHTMLString("<!doctype html><main>\(html)</main>", baseURL: url ?? platform.portal)
      for _ in 0..<100 {
        try await Task.sleep(nanoseconds: 30_000_000)
        if !web.isLoading { break }
      }
      window.contentView?.layoutSubtreeIfNeeded()
      let script = try platform.readScript(root: resources)
      let text = try await web.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient) as? String
      guard let text, !text.contains("Private Reviewer"), !text.contains("Ignored author") else {
        throw AppError.invalid("unexpected portal payload")
      }
      return try SubmissionPortal.parse(text, for: platform)
    }
    let monitors = ReviewPlatform.allCases.map { ReviewMonitor(root: temp, platform: $0) }
    try check(monitors.count == 7 && Set(monitors.map(\.file)).count == 7 &&
              Set(monitors.map(\.board.session)).count == 7, "separate files and WebKit stores for seven platforms")
    for provider in ReviewPlatform.allCases {
      try check(provider.allowsWebsite(provider.portal) &&
        !provider.allowsWebsite(URL(string:"https://\(provider.portal.host!).example.org/")) &&
        !provider.allowsWebsite(URL(string:"http://\(provider.portal.host!)/")) &&
        !provider.allowsWebsite(URL(string:"https://someone@\(provider.portal.host!)/")) &&
        !provider.allowsWebsite(URL(string:"https://\(provider.portal.host!):81/")), "\(provider.rawValue) restricts web destinations")
    }
    try check(!ReviewPlatform.wiley.isAuthorPage(URL(string:"https://wiley.scienceconnect.io/login")) &&
              !ReviewPlatform.taylor.isAuthorPage(URL(string:"https://accounts.taylorfrancis.com/identity")) &&
              !ReviewPlatform.cmt.isAuthorPage(URL(string:"https://cmt3.research.microsoft.com/User/Login")) &&
              !ReviewPlatform.springer.isAuthorPage(URL(string:"https://idp.springernature.com/auth/personal")) &&
              !ReviewPlatform.elsevier.isAuthorPage(ReviewPlatform.elsevier.portal), "login and lookup forms are never eligible")
    let list = """
    <h1>Conference List</h1><a class="active">My Conferences (1)</a><a>All Conferences</a>
    <table><tr><th>Name</th></tr><tr><td><a href="/Demo2027/">Demo</a></td></tr>
    <tr><td><a href="https://example.org/Fake/">Other</a></td></tr></table>
    """
    try check(try await read(list, .cmt)?.sites == ["Demo2027"] &&
              SubmissionPortal.conference("../Account") == nil && SubmissionPortal.conference("Api") == nil,
              "CMT enumerates only same-origin conferences")
    let cmt = """
    <h2>Author Console</h2>
    <table><thead><tr><th>Paper ID</th><th>Title</th><th>Authors</th><th>Status</th></tr></thead>
    <tbody><tr><td>123</td><td><strong>Indoor maps</strong> Show abstract</td><td>Ignored author</td><td>Under Review</td></tr></tbody></table>
    """
    let conference = SubmissionPortal.conference("Demo2027")!
    let row = try await read(cmt, .cmt, at: conference)!.rows!.first!
    let paper = try row.paper(.cmt, at: now)
    try check(paper.title == "Indoor maps" && paper.manuscriptID == "123" &&
              paper.journalStatus == "Under Review" && paper.link == conference, "CMT reads status and links back to the right venue")
    do {
      _ = try await read(cmt.replacingOccurrences(of: "Author Console", with: "Reviewer Console"), .cmt, at: conference)
      throw AppError.invalid("reviewer console")
    } catch OpenReviewIssue.authorPage { print("PASS CMT ignores reviewer assignments") }

    let table = """
    <h1>My submissions</h1><table>
    <tr><th>Title</th><th>Journal</th><th>Manuscript ID</th><th>Status</th></tr>
    <tr><td>Model adaptation</td><td>Test Journal</td><td>T-7</td><td>With Editor</td></tr>
    <tr hidden><td>Private Reviewer</td><td>Test</td><td>T-9</td><td>Submitted</td></tr>
    <tr><td>Draft paper</td><td>Test</td><td>T-10</td><td>Draft</td></tr></table>
    <section data-role="reviewer"><article data-journal="Test" data-title="Private Reviewer" data-status="Submitted">Reviewer</article></section>
    """
    for provider in [ReviewPlatform.wiley, .taylor] {
      let data = try await read(table, provider)
      try check(data?.rows?.count == 1 && data?.rows?.first?.status == "With Editor", "\(provider.rawValue) excludes drafts, hidden rows and reviewer tasks")
      try check(try await read("<h1>Loading</h1>", provider) == nil, "\(provider.rawValue) does not treat a loading page as an empty author list")
      do {
        _ = try await read(table + "<button>Next page</button>", provider)
        throw AppError.invalid("incomplete list")
      } catch OpenReviewIssue.partial { print("PASS \(provider.rawValue) preserves data on partial lists") }
    }
    let card = """
    <h1>Your research</h1><button role="tab" aria-selected="true" aria-controls="submitted">Submitted (1)</button>
    <div id="submitted"><article data-submission-id="SN-1" data-journal="Test Journal" data-status="With Editor"><h3>Visible paper</h3></article></div>
    <div id="published"><article data-submission-id="SN-2" data-journal="Test Journal" data-status="Published"><h3>Private Reviewer</h3></article></div>
    """
    let springer = try await read(card, .springer)
    try check(springer?.rows?.count == 1 && springer?.rows?.first?.title == "Visible paper", "Springer imports Submitted only")
    let elsevier = """
    <h2 data-cy="details-manuscript-title">Example manuscript</h2>
    <p data-cy="details-manuscriptnumber">Manuscript Number: PR-1</p><p data-cy="details-journalname">期刊：Example</p>
    <p data-cy="details-manuscript-status">当前进度：Under Review</p>
    <p data-cy="details-amount-reviewersInvited">5+</p><p data-cy="details-amount-reviewersAccepted">3</p>
    <p data-cy="details-amount-reviewersCompleted">1</p>
    """
    let result = SubmissionPortal.resultURL("fixture-access-id")!
    try check(SubmissionPortal.resultID(result) == "fixture-access-id" && SubmissionPortal.resultURL("abc&next=x") == nil &&
              SubmissionPortal.resultID(URL(string: result.absoluteString + "&id=extra")) == nil, "result links are reconstructed and validated")
    let row1 = try await read(elsevier, .elsevier, at: result)!.rows!.first!
    try check(row1.reviewsInvited == "5+" && row1.reviewsCompleted == "1", "Elsevier visible review counts")
    do {
      _ = try await read("<h2>请先完成安全验证</h2>" + elsevier, .elsevier, at: result)
      throw AppError.invalid("verification")
    } catch OpenReviewIssue.verify { print("PASS verification never imports stale results") }
    let samples: [ReviewPlatform: SubmissionPortal.Row] = [.cmt:row, .springer:springer!.rows!.first!, .elsevier:row1,
        .taylor:try await read(table, .taylor)!.rows!.first!, .wiley:try await read(table,.wiley)!.rows!.first!]
    for (platform, sample) in samples {
      let monitor = monitors.first { $0.platform == platform }!
      let id = platform.key + ":" + monitor.board.session.uuidString
      let old = try sample.paper(platform, at: now)
      let ok = await monitor.refresh(force:true,now:now) { ReviewSnapshot(profile: id, papers: [old]) }
      try check(ok && monitor.board.pending.isEmpty, "\(platform.rawValue) initial import is silent")
      let next = now.addingTimeInterval(86400)
      var update = sample
      if platform == .elsevier { update.reviewsCompleted = "2" }
      else { update = .init(title:sample.title, publication:sample.publication, number:sample.number, status:"Accepted") }
      let refreshed = await monitor.refresh(now:next) { ReviewSnapshot(profile: id, papers: [try update.paper(platform, at: next)]) }
      let events = monitor.board.events(now: next, lang: .zhHans, zone: Shixu.beijing)
      let saved = try String(contentsOf: monitor.file, encoding: .utf8)
      try check(refreshed && events.count == 1 && events.first?.reviewPlatform == platform &&
                events.first?.reviewRoute == old.route && !events[0].title.contains(sample.title) &&
                !saved.contains("fixture-access-id"), "\(platform.rawValue) daily update produces one private routed alert")
      let again = ReviewMonitor(root: temp, platform: platform)
      try check(!again.board.dueForCheck(at: next.addingTimeInterval(86399)) && again.board.lastSync == next,
                "\(platform.rawValue) schedule persists")
    }
    var tracker = ReviewBoard()
    let key = "elsevier:" + tracker.session.uuidString
    let another = SubmissionPortal.Row(title:"Second paper",publication:"Other",number:"E-200",status:"With Editor")
    for item in [row1, another] {
      try tracker.apply(ReviewSnapshot(profile:key, papers:[try item.paper(.elsevier, at:now)], incremental:true),now:now)
    }
    try check(tracker.papers.count == 2 && tracker.papers.allSatisfy(\.current), "adding an Elsevier result retains prior papers")
  }
}
