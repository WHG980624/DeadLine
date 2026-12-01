import AppKit
import Observation

enum AppError: LocalizedError {
  case invalid(String)
  var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}
enum JSONCodec {
  static var encoder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }
  static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}
struct ReminderData: Codable {
  var schemaVersion = 1
  var catalog: Shixu.Catalog
  var subscriptions: [Subscription]
  var conferenceEnabled = true
  var subscriptionEnabled = true
  var reminderDays = ReminderPlanner.paperDays
  var muted: Set<String> = []
  var migratedAt: Date?
  var ccfddlLastSync: Date?
  var reminderLedger: ReminderLedger?
  mutating func adoptAwakeReminders() {
    guard reminderLedger == nil else { return }
    reminderDays = ReminderPlanner.paperDays
    reminderLedger = ReminderLedger()
  }
  func validate() throws {
    guard schemaVersion == 1 else { throw AppError.invalid("暂不支持这个资料版本") }
    try catalog.validate()
    guard Set(subscriptions.map(\.id)).count == subscriptions.count else { throw AppError.invalid("订阅 ID 重复") }
    for s in subscriptions {
      guard !s.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, s.amount >= 0,
        TimeZone(identifier: s.timeZone) != nil, s.customDays > 0,
        ["active", "expired", "paused", "cancelled"].contains(s.status), !s.currency.isEmpty
      else { throw AppError.invalid("订阅名称、金额、周期或时区无效") }
    }
  }
  var deadlines: [Shixu.DeadlineItem] {
    var p = Shixu.Preferences(); p.muted = muted
    return Shixu.deadlines(catalog, p)
  }
}
@MainActor @Observable final class ReminderStore {
  nonisolated static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ShixuReminders")
  let file: URL
  let feedCacheFile: URL
  var data: ReminderData
  var error: String?
  var blocked = false
  var now = Date()
  var section = 0
  var notificationText = "正在核对提醒"
  var notificationAllowed = false
  var ccfddlFeed: CCFDDL.Feed?
  private(set) var directoryLoading = false
  var directoryError: String?
  private var syncing = false
  private var resync = false
  private var requestNotificationPermission = false
  private var legacySchedulesRemoved = false
  var canDeliverReminders: () -> Bool = { false }
  private var lastCCFDDLAttempt: Date?
  private(set) var ccfddlSyncing = false
  private(set) var ccfddlFailed = false
  var onChange: (() -> Void)?
  init(root: URL = directory) {
    file = root.appendingPathComponent("state.json")
    feedCacheFile = root.appendingPathComponent("ccfddl-cache.json")
    data = ReminderData(catalog: .init(version: 1, verifiedOn: "2026-11-23", rankingSource: "", conferences: []), subscriptions: [])
    if let cached = try? Data(contentsOf: feedCacheFile),
       let decoded = try? JSONDecoder().decode(CCFDDL.Feed.self, from: cached),
       !decoded.conferences.isEmpty {
      ccfddlFeed = decoded
    }
    do {
      if FileManager.default.fileExists(atPath: file.path) {
        data = try JSONCodec.decoder.decode(ReminderData.self, from: Data(contentsOf: file))
      } else {
        guard let seed = Bundle.main.url(forResource: "conferences", withExtension: "json") else { throw AppError.invalid("没有找到会议资料") }
        data.catalog = try JSONDecoder().decode(Shixu.Catalog.self, from: Data(contentsOf: seed))
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      }
      try data.validate()
      if data.reminderLedger == nil {
        data.adoptAwakeReminders()
        try JSONCodec.encoder.encode(data).write(to: file, options: .atomic)
      }
    } catch { blocked = true; self.error = "资料未能完整读取，原文件已保留。" + error.localizedDescription }
  }
  private func commit(_ draft: ReminderData) throws {
    try draft.validate()
    try JSONCodec.encoder.encode(draft).write(to: file, options: .atomic)
    data = draft; now = Date(); onChange?()
  }
  @discardableResult
  func update(_ change: (inout ReminderData) throws -> Void) -> Bool {
    guard !blocked else { return false }
    do {
      var draft = data; try change(&draft); try commit(draft)
      Task { await refreshNotifications() }
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  var ccfddlStatus: String {
    if ccfddlSyncing { return "同步中…" }
    if ccfddlFailed { return "同步失败，保留原日期" }
    guard let last = data.ccfddlLastSync else { return "尚未同步" }
    return "上次 " + Shixu.dateText(last)
  }
  func loadDirectory(force: Bool = false) async {
    guard !directoryLoading else { return }
    if !force && ccfddlFeed != nil { return }
    directoryLoading = true
    directoryError = nil
    defer { directoryLoading = false }
    do {
      let (feed, raw) = try await CCFDDL.downloadWithRawData()
      try? FileManager.default.createDirectory(at: feedCacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? raw.write(to: feedCacheFile, options: .atomic)
      ccfddlFeed = feed
    } catch {
      directoryError = error.localizedDescription
    }
  }
  var trackedSeriesKeys: Set<String> {
    Set(data.catalog.conferences.map { CCFDDL.seriesKey($0.name) })
  }
  func isTracking(seriesKey: String) -> Bool {
    trackedSeriesKeys.contains(seriesKey)
  }
  func toggleTracking(_ series: CCFDDL.Series) {
    let key = CCFDDL.seriesKey(series.title)
    update { d in
      let matchingIDs = Set(d.catalog.conferences.filter { CCFDDL.seriesKey($0.name) == key }.map(\.id))
      if !matchingIDs.isEmpty {
        d.catalog.conferences.removeAll { matchingIDs.contains($0.id) }
        d.muted.subtract(matchingIDs)
      } else {
        let existingIDs = Set(d.catalog.conferences.map(\.id))
        let added = CCFDDL.makeConference(from: series, now: Date(), existingIDs: existingIDs)
        d.catalog.conferences.append(added)
      }
    }
  }
  func refreshConferenceFeed(force: Bool = false) async {
    guard !blocked, !ccfddlSyncing else { return }
    let started = Date()
    if !force {
      if let last = data.ccfddlLastSync, (0..<86400).contains(started.timeIntervalSince(last)) { return }
      if let attempt = lastCCFDDLAttempt, (0..<3600).contains(started.timeIntervalSince(attempt)) { return }
    }
    lastCCFDDLAttempt = started
    ccfddlSyncing = true
    defer { ccfddlSyncing = false }
    do {
      let (feed, raw) = try await CCFDDL.downloadWithRawData()
      try? raw.write(to: feedCacheFile, options: .atomic)
      ccfddlFeed = feed
      directoryError = nil
      let checked = Date()
      var draft = data
      let merged = try CCFDDL.merge(feed, into: draft.catalog, now: checked)
      let publications = ReminderPlanner.firstPublication(draft.catalog, merged, now: checked)
      draft.reminderLedger?.pendingAnnouncements.formUnion(publications)
      draft.catalog = merged
      draft.ccfddlLastSync = checked
      let changed = draft.catalog.conferences != data.catalog.conferences
      try commit(draft)
      ccfddlFailed = false
      if changed { await refreshNotifications() }
    } catch {
      ccfddlFailed = true
    }
  }
  func save(_ subscription: Subscription) {
    update { d in
      if let i = d.subscriptions.firstIndex(where: { $0.id == subscription.id }) { d.subscriptions[i] = subscription }
      else { d.subscriptions.append(subscription) }
    }
  }
  func save(_ conference: Shixu.Conference, editing original: Shixu.Conference?) -> Bool {
    update { d in
      if let original {
        guard let i = d.catalog.conferences.firstIndex(where: { $0.id == original.id }) else {
          throw AppError.invalid("这条会议记录已不存在。")
        }
        d.catalog.conferences[i] = try d.catalog.conferences[i].applyingEdits(conference, from: original)
      } else {
        var added = conference
        added.submissionStages = Shixu.resolvedSubmissionStages(added)
        d.catalog.conferences.append(added)
      }
    }
  }
  func decide(_ subscription: Subscription, renewed: Bool) {
    update { d in
      guard let i = d.subscriptions.firstIndex(where: { $0.id == subscription.id }), d.subscriptions[i] == subscription else { return }
      d.subscriptions[i] = try subscription.recordingRenewal(renewed)
    }
  }
  func refreshNotifications(requestPermission: Bool = false) async {
    requestNotificationPermission = requestNotificationPermission || requestPermission
    if syncing { resync = true; return }
    syncing = true
    defer { syncing = false }
    repeat {
      resync = false
      do {
        if !legacySchedulesRemoved {
          // The old clock-based requests must stop even when the data migration failed.
          await ReminderNotifications.removeLegacySchedules()
          legacySchedulesRemoved = true
        }
        guard !blocked else {
          notificationText = "资料读取或迁移失败，提醒暂停"
          return
        }
        let ask = requestNotificationPermission && canDeliverReminders()
        if ask { requestNotificationPermission = false }
        notificationAllowed = try await ReminderNotifications.authorized(requestPermission: ask)
        notificationText = notificationAllowed ? "Mac 醒着并解锁时检查提醒" : "请允许 DeadLine 发送通知"
        guard notificationAllowed else { continue }
        let events = ReminderPlanner.ready(data, now: Date(), awake: canDeliverReminders())
        for event in events {
          guard canDeliverReminders(), !resync, Date() < event.deadline else { break }
          try await ReminderNotifications.deliver(event)
          var draft = data
          draft.reminderLedger?.record(event, now: Date())
          try commit(draft)
        }
      } catch { notificationText = "未能发送提醒：" + error.localizedDescription }
    } while resync
  }
  var attentionCount: Int {
    data.subscriptions.filter { $0.status == "active" && $0.daysUntilRenewal(at: now) <= 1 }.count
      + data.deadlines.filter { !$0.muted && $0.due > now && $0.due.timeIntervalSince(now) <= 86400 }.count
  }
}
