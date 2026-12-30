import AppKit
import WebKit
import UserNotifications

// All cases use inert, local HTML and synthetic manuscript metadata.
@main @MainActor private enum IEEEIntegration {
  static func main() async throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 840), styleMask: [.borderless],
                          backing: .buffered, defer: false)
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.preferences.inactiveSchedulingPolicy = .throttle
    let view = WKWebView(frame: .zero, configuration: config)
    window.contentView = view
    defer { window.contentView = nil }
    func check(_ good: Bool, _ name: String) throws {
      guard good else { throw AppError.invalid(name) }
      print("PASS \(name)")
    }
    func parse(_ html: String, at url: URL = IEEEPortal.dashboard) async throws -> IEEEPortal.Page? {
      view.loadHTMLString("<!doctype html><html><body><main>\(html)</main></body></html>",baseURL: url)
      for _ in 0..<90 {
        try await Task.sleep(nanoseconds: 40_000_000)
        if !view.isLoading { break }
      }
      window.contentView?.layoutSubtreeIfNeeded()
      let value = try await view.callAsyncJavaScript(IEEEPortal.readPage,arguments:[:],in:nil,contentWorld:.defaultClient)
      guard let json = value as? String else { return nil }
      return try JSONDecoder().decode(IEEEPortal.Page.self,from:Data(json.utf8))
    }
    let html = """
    <h1>My Manuscripts</h1>
    <section><h2>Under Consideration</h2>
      <article><h3>Under Review</h3><span>TPAMI-2026-0312</span>
        <p>Scene Representations for Semantic Maps</p>
        <p>IEEE Transactions on Pattern Analysis and Machine Intelligence</p>
        <div>Created</div><div>Oct 18, 2026</div><div>Received</div><div>Oct 20, 2026</div>
        <footer><a href='#'>View Submission</a></footer>
      </article>
      <article hidden><h3>Accepted</h3><span>TIP-2025-0999</span><p>Hidden</p>
        <p>IEEE TIP</p><div>Created</div><div>Oct 2, 2026</div><a>View Submission</a></article>
    </section>
    <section><h2>Review Assignments</h2><article><h3>Under Review</h3><span>XYZ-2025-9999</span>
      <p>Reviewer task</p><p>IEEE Test</p><div>Created</div><div>Oct 10, 2026</div>
      <a>View Submission</a></article></section>
    """
    try check(IEEEPortal.allows(URL(string:"https://usermanagement.chronoshub.tech/connect/authorize"))
              && IEEEPortal.allows(URL(string:"https://services10.ieee.org/idp/SSO.saml2"))
              && !IEEEPortal.allows(URL(string:"https://ieee.org.fake.invalid/"))
              && !IEEEPortal.allows(URL(string:"https://user@publishingportal.ieee.org/app/dashboard"))
              && !IEEEPortal.allows(URL(string:"http://publishingportal.ieee.org/app/dashboard")), "IEEE sign-in and redirect origin policy")
    try check(try await parse(html,at: IEEEPortal.login) == nil, "no extraction on login page")
    func prompt(_ html: String, at url: URL = IEEEPortal.login) async throws -> String? {
      _ = try await parse(html, at: url)
      return try await view.callAsyncJavaScript(IEEEPortal.visiblePrompt, arguments: [:], in: nil,
                                               contentWorld: .defaultClient) as? String
    }
    try check(try await prompt("<input type='password' hidden><span>Redirecting…</span>") == nil,
              "invisible login fields are not an expired session")
    try check(try await prompt("<button>Sign in with IEEE</button>") == "signIn",
              "the standalone portal sign-in action is recognized")
    try check(try await prompt("<button>Sign in with IEEE</button>", at: IEEEPortal.dashboard) == nil,
              "a navigation link on the dashboard is not an expired session")
    try check(try await prompt("<input type='password'>") == "signIn", "detects a visible login form")
    try check(try await prompt("<input autocomplete='one-time-code'>") == "verify", "verification is distinct from login")
    var checkPrompt = IEEEPortal.PromptCheck()
    try check((0..<5).allSatisfy { _ in checkPrompt.observe(.signIn) == nil }, "short-lived login prompt ignored")
    try check(checkPrompt.observe(nil) == nil && checkPrompt.observe(.signIn) == nil, "redirect clears observations")
    for _ in 0..<5 { _ = checkPrompt.observe(.verify) }
    try check(checkPrompt.observe(.verify) == .verify, "only a stable challenge requests verification")
    try check(try await parse("<h2>Review assignments</h2>") == nil, "reviewer dashboard is not an empty author list")
    try check(try await parse("<h1>My Manuscripts</h1><p>Loading…</p>") == nil, "loading page does not erase history")
    let empty = try await parse("<h1>My Manuscripts</h1><p>You have no manuscripts yet.</p>")
    try check(empty?.empty == true && empty?.cards.count == 0, "explicitly empty dashboard recognized")
    guard let page = try await parse(html), let item = page.cards.first else {throw AppError.invalid("author board")}
    try check(page.cards.count == 1 && item.code == "TPAMI-2026-0312" && item.status == "Under Review"
              && item.title == "Scene Representations for Semantic Maps" && item.received == "Oct 20, 2026"
              && item.journal.hasPrefix("IEEE Transactions"), "reads one author card, ignoring reviewer and hidden items")
    let labels = """
    <section><h1>My Submissions</h1>
    <ul><li><div>IEEE TIP</div><h3>Local Image Features</h3><div>Manuscript ID: TIP-2026-2046.R1</div>
      <div>Submission Status: Major Revision</div><div>Due by 10 January 2027</div></li>
      <li><div>IEEE TIP</div><h3>Unsubmitted document</h3><div>Manuscript ID: TIP-2026-2050</div><div>Submission Status: Draft</div></li>
    </ul><button aria-label="Next page">Next</button></section>
    """
    let labelled = try await parse(labels)
    try check(labelled?.cards.count == 1 && labelled?.cards[0].due == "10 January 2027"
              && labelled?.cards[0].status == "Major Revision" && labelled?.next == true,
              "parses labelled statuses and date-only deadlines, skips drafts, detects more pages")
    let stale = try await view.callAsyncJavaScript(IEEEPortal.readPage,arguments:["advanceFrom":["other"]],in:nil,contentWorld:.defaultClient)
    try check(stale as? Bool == false,"a changed page cannot trigger navigation")
    let advanced = try await view.callAsyncJavaScript(IEEEPortal.readPage,arguments:["advanceFrom":["TIP-2026-2046.R1"]],in:nil,contentWorld:.defaultClient)
    try check(advanced as? Bool == true,"stable author page can advance to the next manuscript page")
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("IEEE-test-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let time = Date(timeIntervalSince1970: 1_800_000_000)
    let monitor = ReviewMonitor(root: root, platform: .ieee)
    let profile = "ieee:" + monitor.board.session.uuidString
    func sync(_ cards: [IEEEPortal.Card], minutes: Int) async -> Bool {
      let checked = time.addingTimeInterval(TimeInterval(60 * minutes))
      return await monitor.refresh(force:true,now:checked) {
        ReviewSnapshot(profile: profile, papers: try IEEEPortal.papers(cards, at: checked))
      }
    }
    try check(await sync([item],minutes:0) && monitor.board.pending.isEmpty, "IEEE first sync silent")
    try check(await sync([item],minutes:61) && monitor.board.papers.first?.entries.count == 2 && monitor.board.pending.isEmpty, "same state does not add an observation")
    let route = monitor.board.papers[0].route
    var revision = item
    revision.status = "Major Revision"
    revision.due = "30 January 2027"
    try check(await sync([revision],minutes:90) && monitor.board.pending.count == 1, "major revision notification queued")
    let paper = monitor.board.papers[0]
    try check(paper.dueNotice == revision.due && paper.tasks.isEmpty && paper.status(at:time,lang:.zhHans) == "大修",
              "no fabricated time for a date-only deadline")
    var sent = [UNNotificationRequest]()
    for _ in 0..<2 {
      try await monitor.deliver(awake:{true},lang:.zhHans,zone:Shixu.beijing,now:time.addingTimeInterval(90*60)) {
        sent.append(ReminderNotifications.request(for:$0))
      }
    }
    try check(sent.count == 1 && sent[0].content.title == "IEEE · 大修" && !sent[0].content.body.contains(item.title) &&
              sent[0].content.userInfo["reviewPlatform"] as? String == "IEEE" &&
              sent[0].content.userInfo["submission"] as? String == route.uuidString, "one private notification routed to the IEEE record")
    let exact = time.addingTimeInterval(4*86400)
    revision.due = ISO8601DateFormatter().string(from:exact)
    try check(await sync([revision],minutes:93) && monitor.board.papers[0].tasks.first?.date == exact, "explicit zoned deadline imported")
    let manual = ReplyDeadline(kind:.revision, date:time.addingTimeInterval(14*86400),start:time)
    try check(monitor.edit(route) { $0.manual = manual }, "local email deadline")
    var resubmission = item
    resubmission.code += ".R1"
    try check(await sync([revision,resubmission],minutes:100) && monitor.board.papers.count == 1 &&
        monitor.board.papers.first?.manual == manual && monitor.board.papers[0].route == route &&
        monitor.board.papers[0].journalStatus == "Under Review", "resubmission has one timeline and preserves manual settings")
    var accepted = resubmission
    accepted.status = "Accepted"
    try check(await sync([accepted],minutes:110) && monitor.board.papers[0].decision?.detail == "Accepted", "final decision on latest revision")
    let result = monitor.board.papers[0]
    try check(result.unread == .decision && result.belongsInHistory(at: time, focus: nil) &&
              result.belongsInHistory(at: time, focus: result.route) && result.manual == manual && result.deadline(at: time) == nil,
              "acceptance moves to history even if unread, focused or carrying an old revision deadline")
    let decisionAlert = monitor.board.events(now: time, lang: .zhHans, zone: Shixu.beijing)
    try check(decisionAlert.count == 1 && decisionAlert.first?.title == "IEEE · 已录用" &&
              decisionAlert.first?.reviewRoute == result.route && decisionAlert.first?.coveredDeadline == nil,
              "archived acceptance keeps its notification route without a stale deadline")
    var archived = result
    archived.unread = nil
    try check(archived.belongsInHistory(at: time, focus: result.route) &&
              archived.belongsInHistory(at: time.addingTimeInterval(30 * 86400), focus: nil), "read decisions stay archived")
    archived.manual = ReplyDeadline(kind: .finalCopy, date: exact, start: nil)
    try check(!archived.belongsInHistory(at: time, focus: nil) && archived.deadline(at: time)?.kind == .finalCopy,
              "a pending final submission stays visible")
    for status in ["Accepted for Publication", "MANUSCRIPT ACCEPTED", "Accept", "Article Accepted", "已录用", "In Production", "Published"] {
      var card = accepted
      card.status = status
      let record = try IEEEPortal.papers([card], at: time)[0]
      try check(record.belongsInHistory(at: time, focus: nil) && record.decision?.detail == status && record.journalStatus == status,
                "archive explicit IEEE outcome: \(status)")
    }
    for status in ["Accepted (Final Files)", "Accept with minor revisions", "Reviewer Accepted", "Decision Made", "Awaiting Decision"] {
      var card = accepted
      card.status = status
      let record = try IEEEPortal.papers([card], at: time)[0]
      try check(!record.belongsInHistory(at: time, focus: nil), "do not infer unconditional acceptance: \(status)")
    }
    var files = accepted
    files.due = ISO8601DateFormatter().string(from: exact)
    let duePaper = try IEEEPortal.papers([files], at: time)[0]
    try check(!duePaper.belongsInHistory(at: time, focus: nil) && duePaper.deadline(at: time)?.kind == .finalCopy,
              "a site-provided final-file deadline still surfaces")
    files.due = "30 January 2027"
    var undated = try IEEEPortal.papers([files], at: time)[0]
    undated.completed.insert(manual.key)
    try check(!undated.belongsInHistory(at: time, focus: nil), "an old revision cannot complete a new date-only final-file request")
    let loaded = ReviewMonitor(root: root,platform:.ieee)
    try check(loaded.board.papers.first?.belongsInHistory(at: time, focus: nil) == true, "archive classification survives restart")
    try check(loaded.board.papers == monitor.board.papers && ReviewMonitor(root:root).board.papers.isEmpty,
              "independent persistent IEEE and OpenReview stores")
    let checkedAt = time.addingTimeInterval(110*60)
    let skipped = await loaded.refresh(now:checkedAt.addingTimeInterval(23*3600)) { throw OpenReviewIssue.network }
    try check(!skipped && loaded.issue == nil, "manual IEEE refresh postpones the next automatic check")
    let resumed = await loaded.refresh(now:checkedAt.addingTimeInterval(2*86400)) {
      ReviewSnapshot(profile: profile, papers: loaded.board.papers)
    }
    try check(resumed && loaded.board.pending.count == monitor.board.pending.count, "missed days trigger one check on wake")
    var other = item
    other.code = "ABC-2026-9999"
    let switched = await sync([other],minutes:120)
    try check(!switched && monitor.issue == .differentAccount && monitor.board.papers == loaded.board.papers,
              "unrelated manuscript set cannot replace this account")
    let failed = await monitor.refresh(force:true) {throw OpenReviewIssue.signIn}
    try check(!failed && monitor.board.papers == loaded.board.papers && monitor.board.reauthenticate,
              "expired session keeps papers and requests website verification")

    let retryRoot = root.appendingPathComponent("recovery")
    var client = ReviewMonitor(root: retryRoot, platform: .ieee)
    let identity = client.board.session
    let snapshot = ReviewSnapshot(profile: "ieee:" + identity.uuidString, papers: loaded.board.papers)
    try check(await client.refresh(force: true, now: time) { snapshot }, "seed a connected IEEE profile")
    var next = time.addingTimeInterval(86400)
    func fail(_ issue: OpenReviewIssue) async throws {
      var called = false
      let success = await client.refresh(now: next) { called = true; throw issue }
      guard called && !success else { throw AppError.invalid("expected scheduled attempt: \(issue)") }
    }
    func restart() { client = ReviewMonitor(root: retryRoot, platform: .ieee) }
    for delay: TimeInterval in [600, 1800, 7200, 21600, 86400, 86400] {
      try await fail(.network)
      restart()
      next.addTimeInterval(delay)
      try check(!client.board.dueForCheck(at: next.addingTimeInterval(-1)) && client.board.dueForCheck(at: next)
                && client.board.session == identity && client.board.papers == snapshot.papers
                && !client.board.reauthenticate && client.board.pending["login"] == nil,
                "offline retry \(Int(delay))s survives relaunch without losing the session, papers or deadlines")
    }
    try check(await client.refresh(now: next) { snapshot } && client.board.ieeeRecovery == nil &&
              client.board.lastAutomaticFailure == nil && !client.board.dueForCheck(at: next.addingTimeInterval(86399)),
              "successful retry restores daily checks")
    next.addTimeInterval(86400)
    try await fail(.signIn)
    restart()
    try check(!client.board.reauthenticate && client.board.pending["login"] == nil && client.issue != .signIn,
              "one unattended prompt only schedules a retry")
    next.addTimeInterval(600)
    try check(await client.refresh(now: next) { snapshot } && client.board.pending["login"] == nil && client.issue == nil,
              "SSO recovers silently")
    next.addTimeInterval(86400)
    try await fail(.signIn)
    next.addTimeInterval(600)
    try await fail(.signIn)
    restart()
    let loginID = client.board.pending["login"]?.id
    try check(client.board.reauthenticate && loginID != nil && client.issue == .signIn,
              "two separate sign-in prompts request one login")
    var loginAlerts = 0
    for _ in 1...2 {
      try await client.deliver(awake: { true }, lang: .zhHans, zone: Shixu.beijing, now: next) { event in
        if event.id == "submission." + (loginID ?? "") { loginAlerts += 1 }
      }
    }
    next.addTimeInterval(86400)
    try await fail(.signIn)
    try check(loginAlerts == 1 && client.board.pending["login"] == nil, "no duplicate sign-in notification")
    next.addTimeInterval(86400)
    try check(await client.refresh(now: next) { snapshot } && !client.board.reauthenticate,
              "a valid session can recover from a prior prompt on the next daily check")
    next.addTimeInterval(86400)
    try await fail(.limited)
    restart()
    var retriedEarly = false
    _ = await client.refresh(force: true, now: next.addingTimeInterval(3599)) { retriedEarly = true; return snapshot }
    try check(!retriedEarly && !client.board.dueForCheck(at: next.addingTimeInterval(3599)),
              "rate limit survives restart and manual refresh")
    next.addTimeInterval(3600)
    try await fail(.verify)
    restart()
    let event = client.board.events(now: next, lang: .zhHans, zone: Shixu.beijing).first
    try check(client.issue == .verify && event?.body.contains("验证") == true &&
              !client.board.dueForCheck(at: next.addingTimeInterval(86400 * 3)), "never repeat an MFA challenge")
    _ = await client.refresh(force: true, now: next) { throw OpenReviewIssue.network }
    try check(client.issue == .verify && client.board.pending["login"] != nil, "an outage keeps the verification action available")
    try check(await client.refresh(force: true, now: next) { snapshot } && client.board.pending["login"] == nil,
              "manual sync after verification clears the pending alert")
    next.addTimeInterval(86400)
    try await fail(.differentAccount)
    try check(client.board.reauthenticate && client.board.ieeeRecovery == nil &&
              !client.board.dueForCheck(at: next.addingTimeInterval(86400 * 4)), "account mismatch stays blocked")
  }
}
