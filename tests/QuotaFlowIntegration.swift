import Foundation
import Darwin

// Standalone entry point. Link the model, store and planner sources, not App.swift.
private typealias Batch = [QuotaFeed: QuotaSnapshot]
private typealias Counts = [QuotaFeed: Int]
private let once: Counts = [.codex: 1, .agyStatus: 1]
private let t = Date(timeIntervalSince1970: 1_800_000_000) // Planner clock; Retry-After uses the store's wall clock.

private struct Failure: Error, CustomStringConvertible { let description: String }
private func equal<T: Equatable>(_ actual: T, _ expected: T, _ why: String, line: Int = #line) throws {
  guard actual == expected else { throw Failure(description: "line \(line), \(why): expected \(expected), got \(actual)") }
}
private func plan(_ id: String, due: Int) -> QuotaSignal {
  .init(id: id, kind: .scheduled, scope: .automatic, publishedAt: t, exactAt: t.addingTimeInterval(Double(due)))
}
private func done(_ id: String) -> QuotaSignal { .init(id: id, kind: .completed, scope: .automatic, publishedAt: t, exactAt: t) }
private func batch(_ at: Date, codex: [QuotaSignal] = [], status: [QuotaSignal] = []) -> Batch {
  [.codex: .init(checkedAt: at, signals: codex), .agyStatus: .init(checkedAt: at, signals: status)]
}
private func keyed(_ batch: Batch) -> [String: QuotaSnapshot] {
  Dictionary(uniqueKeysWithValues: batch.map { ($0.key.rawValue, $0.value) })
}
private func stale(_ snapshot: QuotaSnapshot) -> QuotaSnapshot { var s = snapshot; s.isCurrent = false; return s }

private func seed(_ root: URL) throws {
  try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
  var d = ReminderData(catalog: .init(version: 1, verifiedOn: "2026-12-06", rankingSource: "fixture", conferences: []), subscriptions: [])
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

@MainActor private func partialFailure(_ root: URL) async throws {
  let s = try openStore(root)
  let initial = batch(t, codex: [plan("c0", due: 3600)], status: [plan("a0", due: 4200)])
  try equal(await fetch(s, initial), once, "prime both sources")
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
    try equal(await fetch(restarted, replies), [.agyStatus: 1], "cold-start calls before Retry-After")
  } else {
    let forced = await fetch(s, replies, force: true)
    try equal(forced.filter { $0.key != .agyStatus }, [:], "immediate force does not retry limited source")
    for force in [false, true] {
      s.invalidateQuotaSession() // Opens the batch throttle, NOT the upstream Retry-After window.
      try equal(await fetch(s, replies, force: force), [.agyStatus: 1], "limited source skipped; healthy control called (force=\(force))")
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
  try equal(await fetch(restarted, replies), [.codex: 1], "expired source resumes; pending deadline still respected")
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

@main private enum QuotaFlowIntegration {
  @MainActor static func main() async {
    let cases: [(String, @MainActor (URL) async throws -> Void)] = [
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
