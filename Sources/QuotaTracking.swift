import Foundation

enum QuotaPlatform: String, CaseIterable { case codex, agy }
enum QuotaKind: String, Codable { case scheduled, forecast, completed }
enum QuotaScope: String, Codable { case automatic, credit, unspecified }

enum QuotaFeed: String, CaseIterable {
  case codex, agyStatus
  var platform: QuotaPlatform { self == .codex ? .codex : .agy }
  var creditURL: URL {
    switch self {
    case .codex: return URL(string: "https://codex-resets.com")!
    case .agyStatus: return URL(string: "https://agyreset.com")!
    }
  }
  var endpoint: URL {
    switch self {
    case .codex: return creditURL.appendingPathComponent("api/v1/status")
    case .agyStatus: return creditURL.appendingPathComponent("openapi/v1/status")
    }
  }
  var historyEndpoint: URL {
    switch self {
    case .codex: return URL(string: "https://codex-resets.com/api/v1/resets?limit=10")!
    case .agyStatus: return URL(string: "https://agyreset.com/openapi/v1/records?kind=reset_completed&pageSize=10")!
    }
  }
}

struct QuotaSignal: Codable, Equatable {
  var id: String
  var kind: QuotaKind
  var scope: QuotaScope
  var publishedAt: Date? = nil
  var exactAt: Date? = nil
  var estimatedAt: Date? = nil
  var dateOnly: Bool? = nil
  var startsAt: Date? = nil
  var endsAt: Date? = nil
  var timing: String? = nil
  var sourceURL: URL? = nil
  var models: [String] = []
}

struct QuotaSnapshot: Codable, Equatable {
  var checkedAt: Date
  var signals: [QuotaSignal]
  var isCurrent: Bool = true
}

enum QuotaTracking {
  static let section = 4
  static let refreshInterval: TimeInterval = 15 * 60
  static let lead: TimeInterval = 30 * 60

  static func reminders(cache: [String: QuotaSnapshot], fresh: Set<QuotaFeed>, ledger: ReminderLedger?,
                        now: Date, lang: AppLanguage, zone: TimeZone, awake: Bool) -> [ReminderEvent] {
    guard awake else { return [] }
    let zh = lang.isChinese
    let locale = Locale(identifier: zh ? "zh_CN" : "en_US_POSIX")
    func display(_ date: Date) -> String { Shixu.dateText(date, zh ? "M月d日 HH:mm" : "MMM d HH:mm", timeZone: zone, locale: locale) }
    func displayDate(_ date: Date) -> String { Shixu.dateText(date, zh ? "M月d日" : "MMM d", timeZone: zone, locale: locale) }
    func stamp(_ date: Date?) -> String { date.map { String(Int($0.timeIntervalSince1970)) } ?? "-" }
    var result: [ReminderEvent] = []
    for feed in [QuotaFeed.codex, .agyStatus] where fresh.contains(feed) {
      guard let snapshot = cache[feed.rawValue], snapshot.isCurrent,
            (-60...refreshInterval + 60).contains(now.timeIntervalSince(snapshot.checkedAt)) else { continue }
      let completed = Set(snapshot.signals.filter { $0.kind == .completed }.map(\.id))
      for s in snapshot.signals where s.kind == .scheduled && s.scope == .automatic && !completed.contains(s.id) {
        // 当来源给的是时间范围或估计时间时，绝不触发精确时刻的 30 分钟前提醒。
        let exact = s.startsAt == nil && s.endsAt == nil ? s.exactAt : nil
        let estimatedExpiry = s.dateOnly == true ? s.estimatedAt?.addingTimeInterval(86400) : s.estimatedAt
        guard let expires = exact ?? s.endsAt ?? estimatedExpiry ?? (s.startsAt ?? s.publishedAt)?.addingTimeInterval(86400),
              expires > now else { continue }
        let near = exact.map { $0.timeIntervalSince(now) <= lead } ?? false
        let revision = [stamp(exact), stamp(s.estimatedAt), stamp(s.startsAt), stamp(s.endsAt), s.dateOnly == true ? "d" : "t"].joined(separator: ":")
        let id = "shixu-quota.\(feed.rawValue).\(s.id).\(revision).\(near ? "soon" : "announced")"
        guard ledger?.sent[id] == nil else { continue }
        let name = feed == .codex ? "Codex" : "Antigravity"
        var title = zh ? "\(name) 已公布临时重置" : "\(name) reset announced"
        let text: String
        if let exact {
          if near {
            let minutes = max(1, Int(ceil(exact.timeIntervalSince(now) / 60)))
            title = zh ? "\(name) 约 \(minutes) 分钟后重置" : "\(name) resets in about \(minutes) min"
          }
          text = zh ? "重置时间：\(display(exact))，可提前安排剩余额度。" : "Scheduled for \(display(exact)). Plan any remaining usage before then."
        } else if s.dateOnly == true, let approx = s.estimatedAt ?? s.startsAt ?? s.endsAt {
          text = zh ? "大概是 \(displayDate(approx)) 重置，具体时刻尚未公布。" : "Expected around \(displayDate(approx)); exact time not announced."
        } else if let start = s.startsAt, let end = s.endsAt {
          text = zh ? "大概在 \(display(start)) 至 \(display(end)) 重置。" : "Expected between \(display(start)) and \(display(end))."
        } else if let approx = s.estimatedAt ?? s.endsAt {
          text = zh ? "大概是 \(display(approx)) 重置。" : "Expected around \(display(approx))."
        } else {
          text = zh ? "已有重置预告，具体时间尚未公布。" : "A reset was announced; exact time not yet published."
        }
        result.append(.init(id: id, title: title, body: "\(text) · \(feed.creditURL.host!)", deadline: expires, section: section))
      }
    }
    return result.sorted { $0.deadline < $1.deadline }
  }
}

struct QuotaFetchError: LocalizedError {
  var message: String
  var retryAt: Date? = nil
  var errorDescription: String? { message }
}

enum QuotaHTTP {
  private static let session: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.httpCookieStorage = nil; c.httpShouldSetCookies = false; c.urlCredentialStorage = nil; c.urlCache = nil
    return URLSession(configuration: c)
  }()

  static func load(_ feed: QuotaFeed) async throws -> QuotaSnapshot {
    var request = URLRequest(url: feed.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 14)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("DeadLine/1.3 (macOS; public reset tracker)", forHTTPHeaderField: "User-Agent")
    request.httpShouldHandleCookies = false
    let (raw, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, http.url?.scheme == "https" else { throw URLError(.badServerResponse) }
    guard http.statusCode == 200 else {
      var retry: Date?
      if [429, 503].contains(http.statusCode) {
        let value = http.value(forHTTPHeaderField: "Retry-After") ?? ""
        if let seconds = TimeInterval(value), seconds.isFinite, seconds > 0 { retry = Date().addingTimeInterval(seconds) }
        else {
          let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0)
          f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
          retry = f.date(from: value) ?? Date().addingTimeInterval(QuotaTracking.refreshInterval)
        }
      }
      throw QuotaFetchError(message: "HTTP \(http.statusCode)", retryAt: retry)
    }
    guard raw.count <= 2_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
    var snapshot = try QuotaFeeds.decode(raw, for: feed, now: Date())
    if let history = await loadHistory(feed, now: snapshot.checkedAt) {
      snapshot = QuotaFeeds.mergeHistory(history, into: snapshot)
    }
    return snapshot
  }

  private static func loadHistory(_ feed: QuotaFeed, now: Date) async -> [QuotaSignal]? {
    var request = URLRequest(url: feed.historyEndpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("DeadLine/1.3 (macOS; public reset tracker)", forHTTPHeaderField: "User-Agent")
    request.httpShouldHandleCookies = false
    guard let (raw, response) = try? await session.data(for: request),
          let http = response as? HTTPURLResponse, http.url?.scheme == "https",
          http.statusCode == 200, raw.count <= 2_000_000 else { return nil }
    return try? QuotaFeeds.decodeHistory(raw, for: feed, now: now)
  }
}
