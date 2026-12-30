import AppKit
import Observation
import ServiceManagement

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
  var subscriptionLeadMinutes: [Int]?
  var quotaNotificationsEnabled: Bool?
  // Older backups have no selection. Only explicit personal reminders imply a choice.
  var quotaFeedIDs: Set<String>? = []
  var selectedQuotaFeeds: [QuotaFeed] {
    QuotaFeed.allCases.filter { feed in
      quotaFeedIDs?.contains(feed.rawValue) ?? (naturalResetDates?[feed.rawValue] != nil)
    }
  }
  mutating func selectQuotaFeeds(_ feeds: Set<QuotaFeed>) {
    let ids = Set(feeds.map(\.rawValue))
    quotaFeedIDs = ids
    naturalResetDates = naturalResetDates?.filter { ids.contains($0.key) }
    if naturalResetDates?.isEmpty == true { naturalResetDates = nil }
  }
  var naturalResetDates: [String: Date]?
  var muted: Set<String> = []
  var migratedAt: Date?
  var ccfddlLastSync: Date?
  var reminderLedger: ReminderLedger?
  var language: AppLanguage?
  var timeZonePreference: TimeZonePreference?
  var effectiveLanguage: AppLanguage { language ?? .system }
  var resolvedLanguage: AppLanguage { effectiveLanguage.resolved }
  var effectiveTimeZonePreference: TimeZonePreference { timeZonePreference ?? .system }
  var effectiveSubscriptionLeadMinutes: [Int] {
    subscriptionLeadMinutes ?? ReminderPlanner.defaultSubscriptionLeadMinutes
  }
  mutating func setNaturalReset(_ date: Date?, for feed: QuotaFeed, now: Date) {
    guard date == nil || selectedQuotaFeeds.contains(feed) else { return }
    var dates = (naturalResetDates ?? [:]).filter { $0.value > now }
    dates[feed.rawValue] = date.flatMap { $0 > now ? $0 : nil }
    naturalResetDates = dates.isEmpty ? nil : dates
  }
  func timeZone(for subscription: Subscription) -> TimeZone {
    timeZonePreference != nil
      ? effectiveTimeZonePreference.timeZone
      : (TimeZone(identifier: subscription.timeZone) ?? effectiveTimeZonePreference.timeZone)
  }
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
  let quotaFile: URL
  private let platforms: [ReviewPlatform: ReviewMonitor]
  let submissionBar: SubmissionBar
  var selectedPlatform: ReviewPlatform {
    get { submissionBar.selected ?? .openReview }
    set { submissionBar.select(newValue) }
  }
  var reviewMonitors: [ReviewMonitor] { submissionBar.order.map { monitor(for: $0) } }
  func monitor(for platform: ReviewPlatform) -> ReviewMonitor { platforms[platform]! }
  var openReview: ReviewMonitor { monitor(for: .openReview) }
  var ieee: ReviewMonitor { monitor(for: .ieee) }
  var submissions: ReviewMonitor { monitor(for: selectedPlatform) }
  private let quotaRetryFile: URL
  private(set) var quotaCache: [String: QuotaSnapshot] = [:]
  private(set) var quotaIssues: [String: String] = [:]
  private(set) var quotaLoading = false
  private var quotaFresh = Set<QuotaFeed>()
  private var quotaEpoch: UInt = 0
  private var quotaRetryAt: [String: Date] = [:]
  private var quotaLastAttempt: [QuotaFeed: Date] = [:]
  var data: ReminderData
  var error: String?
  var blocked = false
  var now = Date()
  var section = 0
  var notificationText = AppLanguage.system.resolved.isChinese ? "正在核对提醒" : "Checking reminders"
  var notificationAllowed = false
  var ccfddlFeed: CCFDDL.Feed?
  private(set) var directoryLoading = false
  var directoryError: String?
  enum UpdateCheckState: Equatable {
    case idle, checking, noRelease, upToDate(String), available(tag: String, url: URL), failed
    case installing(String), installFailed(URL)
  }
  private(set) var updateState: UpdateCheckState = .idle
  @ObservationIgnored private var release: DeadLineRelease?
  var canInstallUpdate: Bool { release?.package != nil }
  var launchAtLoginRevision = 0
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
    let monitors = ReviewPlatform.allCases.map { ReviewMonitor(root: root, platform: $0) }
    platforms = Dictionary(uniqueKeysWithValues: monitors.map { ($0.platform, $0) })
    let connected = monitors.filter { $0.board.account != nil || $0.blocked }.map(\.platform)
    submissionBar = SubmissionBar(root: root, connected: connected)
    file = root.appendingPathComponent("state.json")
    feedCacheFile = root.appendingPathComponent("ccfddl-cache.json")
    quotaFile = root.appendingPathComponent("quota-cache.json")
    quotaRetryFile = root.appendingPathComponent("quota-retry.json")
    data = ReminderData(catalog: .init(version: 1, verifiedOn: "2026-11-23", rankingSource: "", conferences: []), subscriptions: [])
    if let raw = try? Data(contentsOf: quotaRetryFile), let saved = try? JSONDecoder().decode([String: Date].self, from: raw) {
      let now = Date()
      quotaRetryAt = saved.filter { QuotaFeed(rawValue: $0.key) != nil && $0.value > now }
      for key in quotaRetryAt.keys { quotaIssues[key] = "Retry-After" }
    }
    if let raw = try? Data(contentsOf: quotaFile), let saved = try? JSONCodec.decoder.decode([String: QuotaSnapshot].self, from: raw) {
      quotaCache = saved
        .filter { QuotaFeed(rawValue: $0.key) != nil }
        .mapValues { var s = $0; s.isCurrent = false; return s }
    }
    if let cached = try? Data(contentsOf: feedCacheFile),
       let decoded = try? JSONDecoder().decode(CCFDDL.Feed.self, from: cached),
       !decoded.conferences.isEmpty {
      ccfddlFeed = decoded
    }
    do {
      if FileManager.default.fileExists(atPath: file.path) {
        data = try JSONCodec.decoder.decode(ReminderData.self, from: Data(contentsOf: file))
      } else {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
      }
      try data.validate()
      if data.reminderLedger == nil || data.quotaFeedIDs == nil {
        if data.quotaFeedIDs == nil { data.selectQuotaFeeds(Set(data.selectedQuotaFeeds)) }
        data.adoptAwakeReminders()
        try JSONCodec.encoder.encode(data).write(to: file, options: .atomic)
      }
      pruneQuotaState()
    } catch {
      blocked = true
      let prefix = AppLanguage.system.resolved.isChinese
        ? "资料未能完整读取，原文件已保留。"
        : "Failed to load saved data; the original file was preserved. "
      self.error = prefix + error.localizedDescription
    }
  }
  private func commit(_ draft: ReminderData) throws {
    try draft.validate()
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONCodec.encoder.encode(draft).write(to: file, options: .atomic)
    let previousFeeds = Set(data.selectedQuotaFeeds)
    data = draft
    now = Date()
    if previousFeeds != Set(draft.selectedQuotaFeeds) {
      // Ignore late responses if the user removes a provider during refresh.
      quotaEpoch &+= 1
      if quotaLoading { quotaLastAttempt.removeAll() }
      pruneQuotaState()
      try? JSONCodec.encoder.encode(quotaCache).write(to: quotaFile, options: .atomic)
    }
    onChange?()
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
  nonisolated static func decodeAndValidateBackup(from data: Data) throws -> ReminderData {
    var decoded = try JSONCodec.decoder.decode(ReminderData.self, from: data)
    decoded.adoptAwakeReminders()
    try decoded.validate()
    return decoded
  }
  @discardableResult
  func applyImportedBackup(_ imported: ReminderData) -> Bool {
    do {
      var normalized = imported
      normalized.adoptAwakeReminders()
      normalized.selectQuotaFeeds(Set(normalized.selectedQuotaFeeds))
      try commit(normalized)
      blocked = false
      error = nil
      Task { await refreshNotifications() }
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  var langPref: AppLanguage { data.effectiveLanguage }
  var lang: AppLanguage { data.resolvedLanguage }
  var tzPref: TimeZonePreference { data.effectiveTimeZonePreference }
  var displayTimeZone: TimeZone { tzPref.timeZone }
  var displayLocale: Locale { lang.isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US_POSIX") }
  var currentVersion: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.1"
  }
  private var legacyLaunchAgentURL: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/LaunchAgents/local.shixu.reminders.plist")
  }
  var launchAtLoginRequiresApproval: Bool {
    _ = launchAtLoginRevision
    return SMAppService.mainApp.status == .requiresApproval
  }
  var launchAtLoginEnabled: Bool {
    _ = launchAtLoginRevision
    return SMAppService.mainApp.status == .enabled
      || SMAppService.mainApp.status == .requiresApproval
      || FileManager.default.fileExists(atPath: legacyLaunchAgentURL.path)
  }
  func openLoginItemsSettings() {
    SMAppService.openSystemSettingsLoginItems()
  }
  func setLaunchAtLogin(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
        if FileManager.default.fileExists(atPath: legacyLaunchAgentURL.path) {
          try? FileManager.default.removeItem(at: legacyLaunchAgentURL)
        }
      } else {
        if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
          try SMAppService.mainApp.unregister()
        }
        if FileManager.default.fileExists(atPath: legacyLaunchAgentURL.path) {
          try FileManager.default.removeItem(at: legacyLaunchAgentURL)
        }
      }
      launchAtLoginRevision += 1
    } catch {
      self.error = lang.isChinese
        ? "未能在设置中修改开机启动：请先将 DeadLine.app 放入「应用程序」文件夹，或在系统设置 → 登录项中添加。"
        : "Couldn't update Login Item automatically. Move DeadLine.app to /Applications or configure it in System Settings → Login Items."
      launchAtLoginRevision += 1
    }
  }
  func checkForUpdates() async {
    if case .checking = updateState { return }
    if case .installing = updateState { return }
    release = nil
    updateState = .checking
    do {
      let (status, data) = try await DeadLineRelease.latest(current: currentVersion)
      let state = Self.releaseStatus(status, data, current: currentVersion)
      if case .available = state { release = try JSONDecoder().decode(DeadLineRelease.self, from: data) }
      updateState = state
    } catch { updateState = .failed }
  }

  nonisolated static func releaseStatus(_ status: Int?, _ raw: Data, current: String) -> UpdateCheckState {
    if status == 404 { return .noRelease }
    guard status == 200, let item = try? JSONDecoder().decode(DeadLineRelease.self, from: raw) else { return .failed }
    if item.draft == true || item.prerelease == true { return .noRelease }
    guard let url = item.page else { return .failed }
    guard isVersion(item.version, newerThan: current) else { return .upToDate(current) }
    return .available(tag: item.tag_name, url: url)
  }

  func installUpdate() async {
    guard case .available(let tag, let url) = updateState,
          let release, release.tag_name == tag, release.package != nil, release.page == url,
          Self.isVersion(tag, newerThan: currentVersion) else { return }
    updateState = .installing(tag)
    let current = currentVersion
    let app = Bundle.main.bundleURL
    do {
      let staged = try await Task.detached(priority: .userInitiated) {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: temp) }
        let image = temp.appendingPathComponent("release.dmg")
        try await release.download(current: current, to: image)
        return try release.prepare(dmg: image, for: app, current: current)
      }.value
      try await DeadLineRelease.replace(installed: app, staged: staged) {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: config)
      }
      NSApp.terminate(nil)
    } catch {
      self.release = nil
      updateState = .installFailed(url)
    }
  }

  nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
    func parts(_ raw: String) -> [Int] {
      let core = raw.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        .split(separator: "-", maxSplits: 1)
        .first ?? ""
      return core
        .split(separator: ".")
        .compactMap { Int($0.prefix(while: \.isNumber)) }
    }
    let a = parts(candidate), b = parts(current)
    let count = max(a.count, b.count)
    guard count > 0 else { return false }
    for i in 0..<count {
      let x = i < a.count ? a[i] : 0
      let y = i < b.count ? b[i] : 0
      if x != y { return x > y }
    }
    return false
  }
  var ccfddlStatus: String {
    if ccfddlSyncing { return lang.isChinese ? "同步中…" : "Syncing…" }
    if ccfddlFailed { return lang.isChinese ? "同步失败，保留原日期" : "Sync failed" }
    guard let last = data.ccfddlLastSync else { return lang.isChinese ? "尚未同步" : "Never" }
    let prefix = lang.isChinese ? "上次 " : "Synced "
    return prefix + Shixu.dateText(last, "MM.dd HH:mm", timeZone: displayTimeZone, locale: displayLocale)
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
    guard !blocked, !ccfddlSyncing, force || !data.catalog.conferences.isEmpty else { return }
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
  private func pruneQuotaState() {
    let selected = Set(data.selectedQuotaFeeds)
    let ids = Set(selected.map(\.rawValue))
    quotaCache = quotaCache.filter { ids.contains($0.key) }
    quotaIssues = quotaIssues.filter { ids.contains($0.key) }
    quotaFresh.formIntersection(selected)
    quotaLastAttempt = quotaLastAttempt.filter { selected.contains($0.key) }
  }

  func invalidateQuotaSession() {
    quotaEpoch &+= 1
    quotaFresh.removeAll()
    quotaLastAttempt.removeAll()
    for key in Array(quotaCache.keys) { quotaCache[key]?.isCurrent = false }
  }

  private func setQuotaRetry(_ deadline: Date?, for key: String) {
    guard quotaRetryAt[key] != deadline else { return }
    quotaRetryAt[key] = deadline
    quotaRetryAt = quotaRetryAt.filter { $0.value > Date() }
    // 收到限流响应就记住期限，不用等其他来源完成，也不修改用户备份。
    try? JSONEncoder().encode(quotaRetryAt).write(to: quotaRetryFile, options: .atomic)
  }

  func refreshQuotaFeeds(force: Bool = false, load: @escaping @Sendable (QuotaFeed) async throws -> QuotaSnapshot = { try await QuotaHTTP.load($0) }) async {
    guard !blocked, !quotaLoading, !data.selectedQuotaFeeds.isEmpty else { return }
    quotaLoading = true
    defer { quotaLoading = false }
    repeat {
      let epoch = quotaEpoch, now = Date()
      let feeds = data.selectedQuotaFeeds.filter { feed in
        if let retry = quotaRetryAt[feed.rawValue], retry > now { return false }
        guard let last = quotaLastAttempt[feed] else { return true }
        return !(0..<(force ? 15 : QuotaTracking.refreshInterval)).contains(now.timeIntervalSince(last))
      }
      guard !feeds.isEmpty else { return }
      for feed in feeds { quotaLastAttempt[feed] = now }
      quotaFresh.subtract(feeds)
      await withTaskGroup(of: (QuotaFeed, Result<QuotaSnapshot, Error>).self) { group in
        for feed in feeds {
          group.addTask { do { return (feed, .success(try await load(feed))) } catch { return (feed, .failure(error)) } }
        }
        for await (feed, result) in group where epoch == quotaEpoch {
          let key = feed.rawValue
          switch result {
          case .success(var snapshot):
            if data.quotaNotificationsEnabled != false {
              snapshot.trackNewReset(after: quotaCache[key], zone: displayTimeZone)
            }
            quotaCache[key] = snapshot
            quotaIssues[key] = nil; setQuotaRetry(nil, for: key)
            if snapshot.isCurrent { quotaFresh.insert(feed) }
          case .failure(let error):
            quotaIssues[key] = error.localizedDescription
            setQuotaRetry((error as? QuotaFetchError)?.retryAt, for: key)
            quotaCache[key]?.isCurrent = false
          }
        }
      }
      // 休眠前发出的请求不能激活唤醒后的旧预告。
      if quotaEpoch != epoch { if canDeliverReminders() { continue }; return }
      try? JSONCodec.encoder.encode(quotaCache).write(to: quotaFile, options: .atomic)
      self.now = Date()
      if canDeliverReminders() { await refreshNotifications() }
      return
    } while true
  }

  func quotaReminders(at date: Date) -> [ReminderEvent] {
    let selected = Set(data.selectedQuotaFeeds)
    guard data.quotaNotificationsEnabled != false, !selected.isEmpty else { return [] }
    let ids = Set(selected.map(\.rawValue))
    return QuotaTracking.reminders(cache: quotaCache, fresh: quotaFresh.intersection(selected), ledger: data.reminderLedger,
                                   now: date, lang: lang, zone: displayTimeZone, awake: canDeliverReminders(),
                                   naturalResets: (data.naturalResetDates ?? [:]).filter { ids.contains($0.key) })
  }

  func save(_ subscription: Subscription) {
    update { d in
      if let i = d.subscriptions.firstIndex(where: { $0.id == subscription.id }) { d.subscriptions[i] = subscription }
      else { d.subscriptions.append(subscription) }
    }
  }
  func save(_ conference: Shixu.Conference, editing original: Shixu.Conference?) -> Bool {
    let missingMsg = lang.isChinese ? "这条会议记录已不存在。" : "This conference entry no longer exists."
    return update { d in
      if let original {
        guard let i = d.catalog.conferences.firstIndex(where: { $0.id == original.id }) else {
          throw AppError.invalid(missingMsg)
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
          notificationText = lang.isChinese ? "资料读取或迁移失败，提醒暂停" : "Data load failed; reminders paused"
          return
        }
        let ask = requestNotificationPermission && canDeliverReminders()
        if ask { requestNotificationPermission = false }
        notificationAllowed = try await ReminderNotifications.authorized(requestPermission: ask)
        notificationText = notificationAllowed
          ? (lang.isChinese ? "Mac 醒着并解锁时检查提醒" : "Checks while Mac is awake & unlocked")
          : (lang.isChinese ? "请允许 DeadLine 发送通知" : "Allow DeadLine notifications")
        guard notificationAllowed else { continue }
        do {
          for monitor in reviewMonitors {
            try await monitor.deliver(awake: { self.canDeliverReminders() && !self.resync && self.submissionBar.order.contains(monitor.platform) },
                                      lang: lang, zone: displayTimeZone, send: ReminderNotifications.deliver)
          }
        } catch {
          notificationText = lang.isChinese ? "投稿提醒投递失败，稍后重试。" : "Submission alert failed. Retrying."
        }
        let checked = Date()
        let events = ReminderPlanner.ready(data, now: checked, awake: canDeliverReminders()) + quotaReminders(at: checked)
        for event in events {
          guard canDeliverReminders(), !resync else { break }
          guard Date() < event.deadline else { continue }
          if event.section == QuotaTracking.section && !quotaReminders(at: Date()).contains(where: { $0.id == event.id }) { continue }
          try await ReminderNotifications.deliver(event)
          var draft = data
          draft.reminderLedger?.record(event, now: Date())
          try commit(draft)
        }
      } catch {
        let prefix = lang.isChinese ? "未能发送提醒：" : "Failed to send reminder: "
        notificationText = prefix + error.localizedDescription
      }
    } while resync
  }
  var attentionCount: Int {
    let dueSoon = reviewMonitors.filter { $0.board.alerts }.flatMap { $0.board.papers }.filter { paper in
      guard let due = paper.deadline(at: now)?.date else { return false }
      return due > now && due.timeIntervalSince(now) <= 86400
    }
    return dueSoon.count
      + data.subscriptions.filter { $0.status == "active" && $0.timeRemaining(at: now) <= 86400 }.count
      + data.deadlines.filter { !$0.muted && $0.due > now && $0.due.timeIntervalSince(now) <= 86400 }.count
  }
}
