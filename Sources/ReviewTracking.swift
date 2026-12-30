import Foundation
import Observation

// Persist only the outcome and backoff step. WebKit owns the actual session.
struct IEEERecovery: Codable {
  enum Reason: String, Codable { case unavailable, limited, signIn, verify }
  let reason: Reason
  let attempts: Int
  private static let delays: [TimeInterval] = [600, 1800, 7200, 21600, 86400]

  init?(_ error: OpenReviewIssue, previous: Self?) {
    switch error {
    case .network, .authorPage, .malformed: reason = .unavailable
    case .limited: reason = .limited
    case .signIn: reason = .signIn
    case .verify: reason = .verify
    default: return nil
    }
    let prior = previous?.reason == reason ? (previous?.attempts ?? 0) : 0
    attempts = min(max(0, prior), Self.delays.count - 1) + 1
  }

  var delay: TimeInterval {
    let step = Self.delays[min(max(attempts, 1), Self.delays.count) - 1]
    return reason == .limited ? max(step, 3600) : step
  }
}

struct ReviewBoard: Codable {
  static let section = 5
  static let interval: TimeInterval = 24 * 60 * 60
  var session = UUID()
  var account: String?
  var platform: ReviewPlatform { ReviewPlatform.matching(account) ?? .openReview }
  var papers: [ReviewPaper] = []
  var lastSync: Date?
  // A failed background check must not turn the 30-second UI timer into a retry loop.
  var lastAutomaticFailure: Date?
  var ieeeRecovery: IEEERecovery?
  var incomplete: Bool?

  var ieeeRetryAt: Date? {
    guard let ieeeRecovery, let lastAutomaticFailure, platform == .ieee, !reauthenticate else { return nil }
    return lastAutomaticFailure.addingTimeInterval(ieeeRecovery.delay)
  }

  func dueForCheck(at now: Date) -> Bool {
    guard account != nil else { return false }
    // A confirmed sign-in page can recover through SSO on a later daily check.
    // Never retrigger a challenge or retry an account mismatch automatically.
    if reauthenticate && !(platform == .ieee && ieeeRecovery?.reason == .signIn) { return false }
    guard let last = lastAutomaticFailure ?? lastSync else { return true }
    if let retry = ieeeRetryAt, now >= last { return now >= retry }
    return !(0..<Self.interval).contains(now.timeIntervalSince(last))
  }

  var alerts = true
  var reauthenticate = false
  var pending: [String: Update] = [:]
  var delivered: [String: Date] = [:]

  struct Update: Codable {
    let id: String
    let kind: ReviewActivity
    let observed: Date
    init(_ kind: ReviewActivity, at now: Date) {
      id = UUID().uuidString
      self.kind = kind
      observed = now
    }
  }

  mutating func apply(_ snapshot: ReviewSnapshot, now: Date) throws {
    guard account == nil || account == snapshot.profile else { throw OpenReviewIssue.differentAccount }
    guard let incoming = ReviewPlatform.matching(snapshot.profile), snapshot.papers.allSatisfy({ $0.platform == incoming }),
          Set(snapshot.papers.map(\.id)).count == snapshot.papers.count
    else { throw OpenReviewIssue.malformed }
    // An author dashboard without a profile ID is bound to its own WebKit store.
    // A single paper lookup or one CMT conference deliberately covers only a subset.
    if incoming != .openReview, !snapshot.incremental, !papers.isEmpty, !snapshot.papers.isEmpty,
       Set(papers.map(\.id)).isDisjoint(with: snapshot.papers.map(\.id)) {
      throw OpenReviewIssue.differentAccount
    }
    let first = lastSync == nil
    var previous = Dictionary(uniqueKeysWithValues: papers.map { ($0.id, $0) })
    var updated = [ReviewPaper]()
    for var paper in snapshot.papers {
      var change: ReviewActivity?
      if let old = previous.removeValue(forKey: paper.id) {
        if paper.journal { IEEEPortal.mergeHistory(&paper, previous: old) }
        paper.route = old.route
        paper.manual = old.manual
        paper.completed = old.completed
        paper.unread = old.unread
        if !snapshot.tasksVerified { paper.tasks = old.tasks }
        change = paper.change(since: old, now: now)
      } else if !first && !snapshot.incremental {
        change = (paper.ieeeOutcome ?? paper.journalStatus).map(IEEEPortal.activity) ?? paper.decision?.kind ?? (paper.reviews.isEmpty ? .submitted : .review)
      }
      if let change {
        paper.unread = change
        if alerts { pending[paper.id] = Update(change, at: now) }
      }
      updated.append(paper)
    }
    // An incomplete sync is not a withdrawal or rejection.
    for var old in previous.values {
      if !snapshot.incremental { old.current = false }
      updated.append(old)
    }
    account = snapshot.profile
    lastSync = now
    incomplete = !snapshot.tasksVerified || snapshot.incomplete || updated.contains(where: { !$0.current })
    lastAutomaticFailure = nil
    ieeeRecovery = nil
    papers = updated
    reauthenticate = false
    pending["login"] = nil
    delivered = delivered.filter { $0.value > now }
  }

  mutating func needsLogin(now: Date) {
    if !reauthenticate && alerts && account != nil { pending["login"] = Update(.signIn, at: now) }
    reauthenticate = true
  }

  func events(now: Date, lang: AppLanguage, zone: TimeZone) -> [ReminderEvent] {
    guard account != nil, alerts else { return [] }
    let zh = lang.isChinese
    var result: [ReminderEvent] = []
    func date(_ due: Date) -> String {
      Shixu.dateText(due, zh ? "M月d日 HH:mm" : "MMM d HH:mm", timeZone: zone, locale: zh ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US_POSIX"))
        + " " + (zone.abbreviation(for: due) ?? zone.identifier)
    }
    if let auth = pending["login"] {
      let verify = platform == .ieee && ieeeRecovery?.reason == .verify
      let body = verify
        ? (zh ? "请在 IEEE 官网完成验证，恢复投稿进度同步。" : "Complete verification on IEEE to resume syncing.")
        : (zh ? "请重新登录，恢复投稿进度同步。" : "Sign in again to resume tracking submissions.")
      result.append(.init(id: "submission." + auth.id, title: platform.rawValue,
                          body: body,
                          deadline: .distantFuture, section: Self.section))
    }
    for paper in papers {
      let due = paper.deadline(at: now).flatMap { $0.date > now ? $0 : nil }
      let deadlineText = due.map {
        zh ? "\($0.kind.label(lang))截止 \(date($0.date))" : "\($0.kind.label(lang)) due \(date($0.date))"
      }
      let change = pending[paper.id]
      let threshold = due.flatMap { next in [1, 24, 168].first { next.date.timeIntervalSince(now) <= Double($0) * 3600 } }
      let dueID = threshold.flatMap { hours in due.map { "submission.due.\(paper.route).\($0.key).\(hours)" } }
      if let change, paper.current {
        let label = change.kind.label(lang)
        let title: String
        if let status = paper.ieeeOutcome ?? paper.journalStatus {
          let stage = IEEEPortal.label(status, lang: lang)
          let update = change.kind == .review ? (zh ? "评审进度更新" : "Review progress") : (zh ? stage : label + " update")
          title = platform.rawValue + " · " + update
        } else {
          title = zh ? "OpenReview · \(label)更新" : "OpenReview · \(label) update"
        }
        let body = deadlineText ?? (zh ? "打开投稿进度查看详情，并留意邮箱通知。" : "Check your submission and email for details.")
        result.append(.init(id: "submission." + change.id, title: title, body: body,
                            deadline: .distantFuture, section: Self.section, reviewRoute: paper.route,
                            coveredDeadline: dueID))
      } else if let due, let dueID, delivered[dueID] == nil, let deadlineText {
        let remain = ReminderPlanner.subscriptionRemainingText(due.date.timeIntervalSince(now), lang: lang)
        result.append(.init(id: dueID, title: zh ? "\(platform.rawValue) · 还剩 \(remain)" : "\(platform.rawValue) · \(remain) left",
                            body: deadlineText, deadline: due.date, section: Self.section, reviewRoute: paper.route))
      }
    }
    for i in result.indices { result[i].reviewPlatform = platform }
    return result
  }

  mutating func record(_ event: ReminderEvent) {
    pending = pending.filter { "submission." + $0.value.id != event.id }
    if event.id.hasPrefix("submission.due.") { delivered[event.id] = event.deadline }
    if let key = event.coveredDeadline, let paper = papers.first(where: { $0.route == event.reviewRoute }),
       let due = (paper.tasks + [paper.manual].compactMap { $0 }).first(where: { key.contains(".\($0.key).") }) {
      delivered[key] = due.date
    }
  }
}

@Observable @MainActor final class ReviewMonitor {
  let file: URL
  let platform: ReviewPlatform
  private(set) var board = ReviewBoard()
  private(set) var issue: OpenReviewIssue?
  private(set) var busy = false
  private(set) var clearing = false
  private(set) var blocked = false
  var focus: UUID?
  @ObservationIgnored private var browser: SubmissionBrowser?
  private var generation: UInt = 0
  private var attempt: Date?

  init(root: URL, platform: ReviewPlatform = .openReview) {
    self.platform = platform
    file = root.appendingPathComponent(platform.filename)
    if FileManager.default.fileExists(atPath: file.path) {
      do {
        let saved = try JSONCodec.decoder.decode(ReviewBoard.self, from: Data(contentsOf: file))
        guard Set(saved.papers.map(\.id)).count == saved.papers.count,
              let account = saved.account, platform.accepts(account), saved.papers.allSatisfy({ $0.platform == platform }) else { throw OpenReviewIssue.storage }
        board = saved
        if saved.reauthenticate { issue = saved.ieeeRecovery?.reason == .verify ? .verify : .signIn }
        else if saved.ieeeRetryAt != nil { issue = saved.ieeeRecovery?.reason == .limited ? .limited : .network }
        else if saved.incomplete == true || saved.lastAutomaticFailure != nil || saved.papers.contains(where: { !$0.current }) { issue = .partial }
      } catch { blocked = true; issue = .storage }
    }
  }

  func website() -> SubmissionBrowser {
    if let browser { return browser }
    let value = SubmissionBrowser(identifier: board.session, platform: platform)
    browser = value
    return value
  }

  @discardableResult private func save(_ draft: ReviewBoard) -> Bool {
    guard !blocked else { return false }
    do {
      let dir = file.deletingLastPathComponent()
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let data = try JSONCodec.encoder.encode(draft)
      let tmp = dir.appendingPathComponent(".\(UUID()).tmp")
      defer { try? FileManager.default.removeItem(at: tmp) }
      guard FileManager.default.createFile(atPath: tmp.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
        throw OpenReviewIssue.storage
      }
      guard rename(tmp.path, file.path) == 0 else { throw OpenReviewIssue.storage }
      board = draft
      if issue == .storage { issue = nil }
      return true
    } catch { issue = .storage; return false }
  }

  @discardableResult func refresh(force: Bool = false, now: Date = Date(),
                                  load: (() async throws -> ReviewSnapshot)? = nil) async -> Bool {
    guard !blocked, !busy, !clearing else { return false }
    if !force {
      guard board.dueForCheck(at: now), browser?.displayingWebsite != true else { return false }
    }
    let cooldown: TimeInterval = issue == .limited ? 3600 : (force ? 0 : 600)
    if platform == .ieee, board.ieeeRecovery?.reason == .limited, let last = board.lastAutomaticFailure,
       (0..<3600).contains(now.timeIntervalSince(last)) { return false }
    if let attempt, (0..<cooldown).contains(now.timeIntervalSince(attempt)) { return false }
    attempt = now
    let epoch = generation
    busy = true
    defer { if epoch == generation { busy = false } }
    do {
      let snapshot: ReviewSnapshot
      if let load { snapshot = try await load() }
      else { snapshot = try await website().sync(expected: board.account, now: now, previous: board.papers) }
      guard epoch == generation else { return false }
      var next = board
      guard platform.accepts(snapshot.profile) else { throw OpenReviewIssue.differentAccount }
      try next.apply(snapshot, now: now)
      guard save(next) else { return false }
      issue = next.incomplete == true ? .partial : nil
      return true
    } catch is CancellationError where platform == .ieee {
      return false
    } catch {
      guard epoch == generation else { return false }
      let failure = (error as? OpenReviewIssue) ?? .network
      if platform == .ieee, board.account != nil,
         let recovery = IEEERecovery(failure, previous: board.ieeeRecovery) {
        // A click while the author is still navigating must not change the saved session.
        if force && failure == .authorPage && browser?.displayingWebsite == true {
          if !board.reauthenticate { issue = .authorPage }
          return false
        }
        var next = board
        next.lastAutomaticFailure = now
        if board.reauthenticate && recovery.reason == .unavailable {
          // A later network error does not resolve an outstanding request for verification.
          if issue != .differentAccount { issue = board.ieeeRecovery?.reason == .verify ? .verify : .signIn }
        } else if board.reauthenticate && failure == .limited {
          issue = .limited
        } else {
          next.ieeeRecovery = recovery
          // Confirm an unattended sign-in prompt on a second, independent visit.
          // A real verification challenge should not be sent a second time.
          if failure == .verify || (failure == .signIn && (force || recovery.attempts >= 2)) {
            next.needsLogin(now: now)
            issue = failure
          } else {
            issue = failure == .limited ? .limited : .network
          }
        }
        save(next)
        return false
      }
      issue = failure
      let needsLogin = [OpenReviewIssue.signIn, .verify, .differentAccount].contains(failure)
      if board.account != nil && (needsLogin || !force) {
        var next = board
        if platform == .ieee { next.ieeeRecovery = nil }
        if needsLogin { next.needsLogin(now: now) }
        if !force { next.lastAutomaticFailure = now }
        save(next)
      }
      return false
    }
  }

  func setAlerts(_ enabled: Bool) {
    var next = board
    next.alerts = enabled
    if !enabled { next.pending.removeAll() }
    save(next)
  }

  @discardableResult func edit(_ route: UUID, change: (inout ReviewPaper) -> Void) -> Bool {
    var next = board
    guard let index = next.papers.firstIndex(where: { $0.route == route }) else { return false }
    change(&next.papers[index])
    return save(next)
  }

  func markRead(_ route: UUID) {
    guard let i = board.papers.firstIndex(where: { $0.route == route && $0.unread != nil }) else { return }
    var draft = board
    draft.papers[i].unread = nil
    draft.pending[draft.papers[i].id] = nil
    save(draft)
  }

  func disconnect() async {
    guard !clearing, !blocked else { return }
    clearing = true
    defer { clearing = false }
    generation &+= 1
    busy = false
    let site = website()
    browser = nil
    await site.clear()
    do {
      if platform == .elsevier { try ManuscriptLinks.clear(session: board.session) }
      if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
      board = ReviewBoard()
      issue = nil
      attempt = nil
      focus = nil
    } catch { issue = .storage }
  }

  func deliver(awake: () -> Bool, lang: AppLanguage, zone: TimeZone, now: Date = Date(),
               send: (ReminderEvent) async throws -> Void) async throws {
    guard !blocked, !clearing, awake() else { return }
    let epoch = generation
    for event in board.events(now: now, lang: lang, zone: zone) {
      guard epoch == generation, !clearing, awake(), board.alerts else { return }
      guard board.events(now: now, lang: lang, zone: zone).contains(where: { $0.id == event.id }) else { continue }
      try await send(event)
      guard epoch == generation else { return }
      var next = board
      next.record(event)
      if !save(next) { return }
    }
  }
}

extension ReminderStore {
  func refreshSubmissionFeeds() {
    let now = Date()
    for monitor in reviewMonitors where !monitor.busy && monitor.board.dueForCheck(at: now) {
      Task { await refreshSubmissions(for: monitor) }
    }
  }

  @discardableResult func refreshSubmissions(for monitor: ReviewMonitor, force: Bool = false) async -> Bool {
    guard !blocked, submissionBar.order.contains(monitor.platform), force || canDeliverReminders() else { return false }
    let synced = await monitor.refresh(force: force)
    if synced || monitor.board.pending["login"] != nil {
      now = Date()
      onChange?()
      await refreshNotifications()
    }
    return synced
  }
}
