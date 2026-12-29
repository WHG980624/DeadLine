import Foundation
import Darwin

// Standalone entry point. Link the model, store and planner sources, not App.swift.
private typealias Batch = [QuotaFeed: QuotaSnapshot]
private typealias Counts = [QuotaFeed: Int]
private let once: Counts = [.codex: 1, .agyStatus: 1, .claude: 1]
private let t = Date(timeIntervalSince1970: 1_800_000_000) // Planner clock; Retry-After uses the store's wall clock.

private struct Failure: Error, CustomStringConvertible { let description: String }
private func equal<T: Equatable>(_ actual: T, _ expected: T, _ why: String, line: Int = #line) throws {
  guard actual == expected else { throw Failure(description: "line \(line), \(why): expected \(expected), got \(actual)") }
}
private func plan(_ id: String, due: Int) -> QuotaSignal {
  .init(id: id, kind: .scheduled, scope: .automatic, publishedAt: t, exactAt: t.addingTimeInterval(Double(due)))
}
private func done(_ id: String) -> QuotaSignal { .init(id: id, kind: .completed, scope: .automatic, publishedAt: t, exactAt: t) }
private func batch(_ at: Date, codex: [QuotaSignal] = [], status: [QuotaSignal] = [], claude: [QuotaSignal] = []) -> Batch {
  [.codex: .init(checkedAt: at, signals: codex), .agyStatus: .init(checkedAt: at, signals: status),
   .claude: .init(checkedAt: at, signals: claude)]
}
private func keyed(_ batch: Batch) -> [String: QuotaSnapshot] {
  Dictionary(uniqueKeysWithValues: batch.map { ($0.key.rawValue, $0.value) })
}
private func stale(_ snapshot: QuotaSnapshot) -> QuotaSnapshot { var s = snapshot; s.isCurrent = false; return s }

private func seed(_ root: URL) throws {
  try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
  var d = ReminderData(catalog: .init(version: 1, verifiedOn: "2026-12-06", rankingSource: "fixture", conferences: []), subscriptions: [])
  d.selectQuotaFeeds(Set(QuotaFeed.allCases))
  d.language = .en; d.timeZonePreference = .beijing; d.reminderLedger = ReminderLedger()
  d.conferenceEnabled = false; d.subscriptionEnabled = false; d.quotaNotificationsEnabled = true
  try d.validate()
  try JSONCodec.encoder.encode(d).write(to: root.appendingPathComponent("state.json"), options: .atomic)
}
@MainActor private func openStore(_ root: URL) throws -> ReminderStore {
  let file = root.appendingPathComponent("state.json")
  guard FileManager.default.fileExists(atPath: file.path) else { throw Failure(description: "missing test seed") }
  let s = ReminderStore(root: root)
  try equal(s.blocked, false, s.error ?? "valid seed must load")
  try equal(s.file, file, "seed path")
  s.canDeliverReminders = { false }
  return s
}
@MainActor private func reloaded(_ s: ReminderStore) throws -> [String: QuotaSnapshot] {
  try openStore(s.file.deletingLastPathComponent()).quotaCache
}
@MainActor private func candidates(_ s: ReminderStore, _ at: Date) -> [ReminderEvent] {
  // No await, update(), refreshNotifications() or ledger write while the gate is true.
  let previous = s.canDeliverReminders
  s.canDeliverReminders = { true }
  defer { s.canDeliverReminders = previous }
  return s.quotaReminders(at: at)
}
private actor Requests {
  private(set) var counts: Counts = [:]
  func record(_ feed: QuotaFeed) { counts[feed, default: 0] += 1 }
}
@MainActor private func fetch(_ s: ReminderStore, _ replies: Batch, errors: [QuotaFeed: QuotaFetchError] = [:],
                             force: Bool = false, beforeReply: @escaping @Sendable (QuotaFeed) async -> Void = { _ in }) async -> Counts {
  precondition(!s.canDeliverReminders(), "test refresh must not access notification services")
  let requests = Requests()
  await s.refreshQuotaFeeds(force: force) { feed in
    await requests.record(feed)
    await beforeReply(feed)
    if let error = errors[feed] { throw error }
    guard let reply = replies[feed] else { throw Failure(description: "missing fixture for \(feed)") }
    return reply
  }
  return await requests.counts
}

@MainActor private func optIn(_ parent: URL) async throws {
  let root = parent.appendingPathComponent("blank")
  let store = ReminderStore(root: root)
  let replies = batch(t, codex: [plan("one", due: 600)], claude: [plan("two", due: 600)])
  try equal(store.blocked, false, "clean store")
  try equal(await fetch(store, replies), [:], "fresh install makes no provider requests")
  try equal(await fetch(store, replies, force: true), [:], "manual refresh cannot subscribe")
  try equal(candidates(store, t), [], "no default reminders")
  store.data.selectQuotaFeeds([.codex])
  try equal(await fetch(store, replies), [.codex: 1], "only Codex selected")
  store.data.selectQuotaFeeds([.codex, .claude])
  try equal(await fetch(store, replies), [.claude: 1], "new selection bypasses other providers’ throttles")
  store.data.setNaturalReset(t.addingTimeInterval(900), for: .claude, now: t)
  store.data.selectQuotaFeeds([.codex])
  try equal(store.data.naturalResetDates, nil, "removing a platform cancels its personal reminder")
  try equal(candidates(store, t).map(\.id).allSatisfy { $0.contains(".codex.") }, true, "no alerts for removed platforms")
  store.data.selectQuotaFeeds([])
  try JSONCodec.encoder.encode(store.data).write(to: store.file, options: .atomic)
  let restored = try openStore(root)
  try equal(restored.quotaCache.isEmpty, true, "no display of unselected cached providers")
  try equal(await fetch(restored, replies, force: true), [:], "empty selection survives restart")
}

@MainActor private func partialFailure(_ root: URL) async throws {
  let s = try openStore(root)
  let initial = batch(t, codex: [plan("c0", due: 3600)], status: [plan("a0", due: 4200)])
  try equal(await fetch(s, initial), once, "prime all sources")
  s.invalidateQuotaSession()
  let next = t.addingTimeInterval(60)
  let new = batch(next, codex: [plan("c1", due: 5400)], status: [plan("a1", due: 4800)])
  let outage = QuotaFetchError(message: "fixture unavailable")
  try equal(await fetch(s, new, errors: [.agyStatus: outage]), once, "partial batch calls")
  var expected = new; expected[.agyStatus] = initial[.agyStatus].map(stale)
  try equal(s.quotaCache, keyed(expected), "failed feed keeps its old payload and timestamp; successful feed advances")
  try equal(try reloaded(s), keyed(expected.mapValues(stale)), "partial batch survives reload")
  try equal(s.quotaIssues, [QuotaFeed.agyStatus.rawValue: outage.message], "error belongs only to its source")
  try equal(candidates(s, next).map(\.deadline), [t.addingTimeInterval(5400)], "only confirmed Codex plan is eligible")
  s.invalidateQuotaSession()
  try equal(await fetch(s, new), once, "recovery calls")
  try equal(s.quotaIssues, [:], "recovered source clears its issue")
  try equal(s.quotaCache, keyed(new), "recovery replaces stale payload")
}

@MainActor private func backoff(_ root: URL, reopen: Bool) async throws {
  let s = try openStore(root), replies = batch(t, status: [done("control")])
  let until = Date().addingTimeInterval(3600)
  let errors: [QuotaFeed: QuotaFetchError] = [.codex: .init(message: "HTTP 429", retryAt: until)]
  try equal(await fetch(s, replies, errors: errors), once, "429 actually received")
  try equal(s.quotaIssues, ["codex": "HTTP 429"], "codex in backoff")
  if reopen {
    let restarted = try openStore(root)
    try equal(restarted.quotaCache["agyStatus"]?.signals, [done("control")], "same root reloaded")
    try equal(await fetch(restarted, replies), [.agyStatus: 1, .claude: 1], "cold-start calls before Retry-After")
  } else {
    let forced = await fetch(s, replies, force: true)
    try equal(forced.filter { $0.key == .codex }, [:], "immediate force does not retry limited source")
    for force in [false, true] {
      s.invalidateQuotaSession() // Opens the batch throttle, NOT the upstream Retry-After window.
      try equal(await fetch(s, replies, force: force), [.agyStatus: 1, .claude: 1], "limited source skipped; healthy control called (force=\(force))")
    }
  }
}

@MainActor private func expiredBackoff(_ root: URL) async throws {
  let store = try openStore(root), replies = batch(t)
  let now = Date()
  let errors: [QuotaFeed: QuotaFetchError] = [.codex: .init(message: "HTTP 429", retryAt: now.addingTimeInterval(-1)),
                                             .agyStatus: .init(message: "HTTP 503", retryAt: now.addingTimeInterval(3600))]
  try equal(await fetch(store, replies, errors: errors), once, "seed different retry deadlines")
  let restarted = try openStore(root)
  try equal(await fetch(restarted, replies), [.codex: 1, .claude: 1], "expired source resumes; pending deadline still respected")
}

@MainActor private func expiryAndWake(_ root: URL) async throws {
  let s = try openStore(root), short = t.addingTimeInterval(120), long = t.addingTimeInterval(3600)
  let live = batch(t, codex: [plan("long", due: 3600)], status: [plan("short", due: 120)])
  try equal(await fetch(s, live), once, "prime fresh cache")
  try equal(candidates(s, t).map(\.deadline), [short, long], "awake positive controls")
  try equal(s.quotaReminders(at: t), [], "asleep with same live cache")
  try equal(candidates(s, short).map(\.deadline), [long], "short plan expires while snapshot is still fresh")
  try equal(candidates(s, t.addingTimeInterval(20 * 60)), [], "snapshot ages out before long plan expires")
  let restarted = try openStore(root)
  try equal(restarted.quotaCache, keyed(live.mapValues(stale)), "recent disk cache retained for display only")
  try equal(candidates(restarted, t), [], "cold start cannot promote even a recent unexpired plan")
  s.invalidateQuotaSession()
  try equal(candidates(s, t), [], "wake requires revalidation even within snapshot TTL")
  let awake = t.addingTimeInterval(180)
  let reply = batch(awake, codex: [plan("confirmed", due: 600)], status: [plan("short", due: 120)])
  try equal(await fetch(s, reply), once, "wake revalidates all feeds")
  try equal(candidates(s, awake).map(\.deadline), [t.addingTimeInterval(600)], "no catch-up of expired event even in a fresh response")
}

private actor Latch {
  private var opened = false
  private var waiters: [CheckedContinuation<Void, Never>] = []
  func wait() async { if !opened { await withCheckedContinuation { waiters.append($0) } } }
  func open() { opened = true; for waiter in waiters { waiter.resume() }; waiters.removeAll() }
}
@MainActor private func invalidateInFlight(_ root: URL) async throws {
  let s = try openStore(root), initial = batch(t, codex: [plan("baseline", due: 3600)])
  try equal(await fetch(s, initial), once, "prime known disk state")
  s.invalidateQuotaSession()
  let entered = Latch(), release = Latch()
  let superseded = batch(t, codex: [plan("late-response", due: 4000)])
  let lateError = QuotaFetchError(message: "superseded 429", retryAt: Date().addingTimeInterval(3600))
  let old = Task { @MainActor in
    let calls = await fetch(s, superseded, errors: [.agyStatus: lateError]) { _ in
      await entered.open(); await release.wait()
    }
    await entered.open() // A short-circuited refresh must fail the test, not hang it.
    return calls
  }
  await entered.wait() // A real request has started; none of the replies can have reached the store.
  let inFlight = s.quotaLoading
  s.invalidateQuotaSession()
  let beforeRelease = candidates(s, t)
  await release.open()
  try equal(await old.value, once, "superseded batch actually completed")
  try equal(inFlight, true, "invalidation raced a live request")
  try equal(beforeRelease, [], "no old reminder while awaiting response")
  try equal(s.quotaCache, keyed(initial.mapValues(stale)), "late successes did not replace cached data")
  try equal(s.quotaIssues, [:], "late error not published")
  try equal(try reloaded(s), keyed(initial.mapValues(stale)), "late payload not persisted")
  try equal(candidates(s, t), [], "old responses could not restore eligibility")
  let latest = batch(t, status: [plan("post-wake", due: 500)])
  try equal(await fetch(s, latest), once, "old 429 did not block the new generation")
  try equal(candidates(s, t).map(\.deadline), [t.addingTimeInterval(500)], "only new generation is eligible")
}

@MainActor private func lifecycle(_ root: URL) async throws {
  let s = try openStore(root), near = t.addingTimeInterval(12 * 60)
  let initial = batch(t, codex: [plan("withdrawn", due: 35 * 60)], status: [plan("fulfilled", due: 39 * 60)])
  try equal(await fetch(s, initial), once, "publish two schedules")
  let announced = candidates(s, t), before = candidates(s, near)
  try equal(announced.map(\.deadline), [t.addingTimeInterval(35 * 60), t.addingTimeInterval(39 * 60)], "new announcements")
  try equal(before.map(\.deadline), announced.map(\.deadline), "both old plans would still be due near reset")
  try equal(Set(before.map(\.id)).isDisjoint(with: announced.map(\.id)), true, "near reminders differ from announcements")
  s.invalidateQuotaSession()
  // Successful empty Codex snapshot = withdrawn. AGY now reports completion and a *different* new plan.
  let updated = batch(near, status: [done("fulfilled"), plan("unrelated", due: 7200)])
  try equal(await fetch(s, updated), once, "refresh cancellation and completion")
  try equal(try reloaded(s), keyed(updated.mapValues(stale)), "authoritative replacements survive reload")
  for at in [near, near.addingTimeInterval(60)] {
    try equal(candidates(s, at).map(\.deadline), [t.addingTimeInterval(7200)], "no catch-up for either old plan; unrelated plan remains live")
  }
  try equal(s.data.reminderLedger?.sent.isEmpty, true, "suppression was not caused by a pre-filled delivery ledger")
}

@MainActor private func claudeAnnouncements(_ root: URL) async throws {
  let s = try openStore(root)
  let first = batch(t, claude: [done("baseline")])
  try equal(await fetch(s, first), once, "load old catalog")
  try equal(candidates(s, t).isEmpty, true, "no alerts when first adding Claude")

  let next = t.addingTimeInterval(900)
  let event = QuotaSignal(id: "confirmed", kind: .completed, scope: .automatic, publishedAt: next, audience: "Max")
  let credit = QuotaSignal(id: "banked", kind: .completed, scope: .credit, publishedAt: next.addingTimeInterval(5))
  let live = batch(next.addingTimeInterval(5), claude: [done("baseline"), credit, event])
  s.invalidateQuotaSession()
  try equal(await fetch(s, live), once, "Claude reset and credit")
  let at = next.addingTimeInterval(10)
  let notices = candidates(s, at)
  try equal(notices.count, 1, "one new automatic announcement, no banked notification")
  guard let notice = notices.first else { throw Failure(description: "missing notice") }
  try equal(notice.section, QuotaTracking.section, "opens quota tab")
  try equal(notice.body.contains("Max") && notice.title.contains("Claude"), true, "notification identifies plan and platform")
  try equal(s.quotaReminders(at: at), [], "no Claude alert when asleep")
  s.data.quotaNotificationsEnabled = false
  try equal(candidates(s, at), [], "master switch covers Claude")
  s.data.quotaNotificationsEnabled = true

  let restarted = try openStore(root)
  try equal(candidates(restarted, at), [], "disk cache never triggers a notification")
  let outage = QuotaFetchError(message: "test offline")
  try equal(await fetch(restarted, live, errors: [.claude: outage]), once, "isolated Claude outage")
  try equal(candidates(restarted, at), [], "no notifications on failed revalidation")
  try equal(restarted.quotaCache["claude"]?.signals, live[.claude]?.signals, "failed refresh keeps Claude records")
  restarted.invalidateQuotaSession()
  try equal(await fetch(restarted, live), once, "revalidate the same announcement")
  try equal(candidates(restarted, at).map(\.id), [notice.id], "undelivered notice survives restart and recovery")
  restarted.data.reminderLedger?.record(notice, now: at)
  try equal(candidates(restarted, at), [], "same notice is never sent twice")
  restarted.invalidateQuotaSession()
  let more = QuotaSignal(id: "another-credit", kind: .completed, scope: .credit, publishedAt: at)
  try equal(await fetch(restarted, batch(at, claude: [event, more])), once, "added a banked reset")
  try equal(candidates(restarted, at), [], "banked resets never alert")

  let later = at.addingTimeInterval(2 * 86400)
  restarted.invalidateQuotaSession()
  let historical = QuotaSignal(id: "old", kind: .completed, scope: .automatic, publishedAt: at.addingTimeInterval(10))
  try equal(await fetch(restarted, batch(later, claude: [historical])), once, "backfill historical data")
  try equal(candidates(restarted, later), [], "no stale notice on backfill")
}

@MainActor private func personalReminders(_ root: URL) async throws {
  let s = try openStore(root), due = t.addingTimeInterval(1800)
  try equal(s.data.naturalResetDates, nil, "existing files have no implicit personal schedule")
  s.data.setNaturalReset(due, for: .agyStatus, now: t)
  s.data.setNaturalReset(t.addingTimeInterval(3600), for: .claude, now: t)
  try JSONCodec.encoder.encode(s.data).write(to: s.file, options: .atomic)
  let reopened = try openStore(root)
  try equal(candidates(reopened, t.addingTimeInterval(-1)), [], "nothing before the 30 minute window")
  try equal(reopened.quotaReminders(at: t), [], "no reminder while asleep")
  let events = candidates(reopened, t)
  try equal(events.count, 1, "one local reminder even when public trackers are offline")
  guard let event = events.first else { throw Failure(description: "missing personal reminder") }
  try equal(event.title.contains("Antigravity") && event.title.contains("routine"), true, "distinct routine label")
  try equal(event.deadline, due, "saved deadline survives restart")
  try equal(reopened.quotaCache.isEmpty, true, "personal refresh is never a public record")
  reopened.data.quotaNotificationsEnabled = false
  try equal(candidates(reopened, t), [], "master switch applies to personal reminders")
  reopened.data.quotaNotificationsEnabled = true
  reopened.data.reminderLedger?.record(event, now: t)
  try equal(candidates(reopened, t.addingTimeInterval(60)), [], "no duplicate reminder")
  reopened.data.setNaturalReset(nil, for: .claude, now: t)
  reopened.data.reminderLedger = ReminderLedger()
  try equal(candidates(reopened, due), [], "never replay expired or removed reminders")
  reopened.data.setNaturalReset(t, for: .codex, now: due)
  try equal(reopened.data.naturalResetDates, nil, "expired times are not rescheduled")
}

@MainActor private func unscheduledReset(_ root: URL) async throws {
  let s = try openStore(root), midnight = Shixu.parseDate("2026-12-29T16:00:00Z")!
  let at = midnight.addingTimeInterval(-100)
  _ = await fetch(s, batch(at.addingTimeInterval(-900)))
  let extra = QuotaSignal(id: "extra", kind: .completed, scope: .automatic, publishedAt: at, models: ["Gemini"])
  let credit = QuotaSignal(id: "ticket", kind: .completed, scope: .credit, publishedAt: at)
  s.invalidateQuotaSession()
  let live = batch(at, codex: [credit], status: [extra])
  _ = await fetch(s, live)
  let events = candidates(s, at)
  try equal(events.count, 1, "new extra reset without advance notice, no credit alerts")
  try equal(events.first?.body.contains("Gemini"), true, "identifies model scope")
  try equal(events.first?.deadline, midnight, "extra reset alert stops at local midnight")
  try equal(candidates(s, midnight), [], "no reset alerts for historical records")
  s.data.setNaturalReset(at.addingTimeInterval(900), for: .agyStatus, now: at)
  try equal(candidates(s, at).count, 2, "a public reset never cancels the user's own timer")
  try equal(s.quotaCache["agyStatus"]?.signals, [extra], "a timer never enters the public feed")
  if let event = events.first { s.data.reminderLedger?.record(event, now: at) }
  s.invalidateQuotaSession()
  _ = await fetch(s, live)
  try equal(candidates(s, at).map(\.deadline), [at.addingTimeInterval(900)], "repeat fetch retains only personal reminder")
}

@main private enum QuotaFlowIntegration {
  @MainActor static func main() async {
    let cases: [(String, @MainActor (URL) async throws -> Void)] = [
      ("fresh install and per-platform opt-in", optIn),
      ("personal reminders, offline delivery and expiry", personalReminders),
      ("unscheduled extra resets and local midnight", unscheduledReset),
      ("Claude history, revalidation, and one-time notification", claudeAnnouncements),
      ("partial failure, persistence and recovery", partialFailure),
      ("per-feed Retry-After on force and wake", { try await backoff($0, reopen: false) }),
      ("cold cache, wake and expiry", expiryAndWake),
      ("in-flight success and failure across generations", invalidateInFlight),
      ("new schedules -> withdrawn/completed -> no old reminder", lifecycle),
      ("Retry-After across store recreation", { try await backoff($0, reopen: true) }),
      ("expired Retry-After resumes only the eligible source", expiredBackoff)
    ]
    let env = ProcessInfo.processInfo.environment
    guard let path = env["TMPDIR"], path.hasPrefix("/"), let home = env["HOME"], home == env["CFFIXED_USER_HOME"] else {
      print("Set TMPDIR and an isolated HOME=CFFIXED_USER_HOME before running this test."); exit(2)
    }
    let scratch = URL(fileURLWithPath: path, isDirectory: true)
    var failures = 0
    for (name, test) in cases {
      let root = scratch.appendingPathComponent("deadline-quota-\(UUID())", isDirectory: true)
      do {
        try seed(root)
        defer { try? FileManager.default.removeItem(at: root) }
        try await test(root)
        print("PASS \(name)")
      } catch { failures += 1; print("FAIL \(name): \(error)") }
    }
    print("\(cases.count - failures)/\(cases.count) passed")
    exit(failures == 0 ? 0 : 1)
  }
}
