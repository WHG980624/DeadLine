import Foundation

/// Public tracker formats only. No network, account state or wall clock here.
enum QuotaFeeds {
  static func decode(_ raw: Data, for feed: QuotaFeed, now: Date) throws -> QuotaSnapshot {
    let decoder = JSONDecoder()
    switch feed {
    case .codex: return try decoder.decode(Codex.self, from: raw).snapshot(now)
    case .agyStatus: return try decoder.decode(AGY.self, from: raw).snapshot(now)
    case .claude: return try decoder.decode(ClaudeCatalog.self, from: raw).snapshot(now)
    }
  }

  static func decodeHistory(_ raw: Data, for feed: QuotaFeed, now: Date) throws -> [QuotaSignal] {
    let decoder = JSONDecoder()
    switch feed {
    case .codex: return try decoder.decode(CodexHistory.self, from: raw).signals(now)
    case .agyStatus: return try decoder.decode(AGYHistory.self, from: raw).signals(now)
    case .claude: return try decode(raw, for: feed, now: now).signals
    }
  }

  static func mergeHistory(_ history: [QuotaSignal], into snapshot: QuotaSnapshot) -> QuotaSnapshot {
    var merged = snapshot
    // The history query can see a completion before the status cache does.
    let finished = Set(history.filter { $0.kind == .completed }.map(\.id))
    merged.signals.removeAll { $0.kind != .completed && finished.contains($0.id) }
    var seen = Set(merged.signals.map(\.id))
    for signal in history where signal.kind == .completed {
      if seen.insert(signal.id).inserted {
        merged.signals.append(signal)
      }
    }
    return merged
  }

  private struct Invalid: LocalizedError {
    let field: String
    init(_ field: String) { self.field = field }
    var errorDescription: String? { "Invalid public quota feed: \(field)" }
  }

  // A missing status slot is a schema error. Only an explicit JSON null says “no record”.
  private struct Slot<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
      let c = try decoder.singleValueContainer()
      value = c.decodeNil() ? nil : try c.decode(T.self)
    }
  }

  private struct Stamp: Decodable {
    let date: Date
    init(from decoder: Decoder) throws {
      let c = try decoder.singleValueContainer()
      if let s = try? c.decode(String.self) {
        if s.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]+)?(?:Z|[+-][0-9]{2}:[0-9]{2})\z"#, options: .regularExpression) != nil {
          let f = s.contains(".") ? Self.fractional : Self.whole
          guard let parsed = f.date(from: s) else { throw Invalid("ISO timestamp") }
          date = parsed; return
        }
        guard [10, 13].contains(s.utf8.count), s.utf8.allSatisfy({ (48...57).contains($0) }),
              let n = Int64(s) else { throw Invalid("timestamp") }
        date = try Self.epoch(n)
      } else {
        date = try Self.epoch(c.decode(Int64.self))
      }
    }
    private static let whole = formatter(""), fractional = formatter(".SSS")
    private static func formatter(_ fraction: String) -> DateFormatter {
      // The non-lenient parser rejects e.g. February 31 instead of moving an event to March.
      let f = DateFormatter()
      f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
      f.timeZone = TimeZone(secondsFromGMT: 0); f.isLenient = false
      f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss" + fraction + "XXXXX"
      return f
    }
    private static func epoch(_ n: Int64) throws -> Date {
      // Disjoint modern Unix seconds / milliseconds; never guess at microseconds, IDs or durations.
      switch n {
      case 1_000_000_000..<4_102_444_800: return Date(timeIntervalSince1970: Double(n))
      case 1_000_000_000_000..<4_102_444_800_000: return Date(timeIntervalSince1970: Double(n) / 1000)
      default: throw Invalid("Unix timestamp unit")
      }
    }
  }

  private struct Source: Decodable { let url: String? }
  private static let postHosts = ["x.com", "twitter.com"]
  private static func link(_ raw: String?, hosts: [String]) -> URL? {
    guard let raw, let c = URLComponents(string: raw), c.scheme?.lowercased() == "https",
          let host = c.host?.lowercased(), hosts.contains(where: { host == $0 || host == "www." + $0 }),
          c.user == nil, c.password == nil, c.rangeOfPort == nil || c.port == 443,
          !raw.contains("\\"), !raw.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.union(.controlCharacters).contains($0) })
    else { return nil }
    return c.url
  }
  private static func identifier(_ id: String) throws -> String {
    guard !id.isEmpty, id.utf8.count <= 256, !id.unicodeScalars.contains(where: {
      CharacterSet.whitespacesAndNewlines.union(.controlCharacters).contains($0)
    }) else { throw Invalid("record id") }
    return id
  }

  // Never copy a post to `timing`. Only keep a short, dedicated window field or our own labels.
  private static let unconfirmed = "时刻未确认 / Time unconfirmed"
  private enum Hint: String {
    case deadline = "截止前 / By the deadline", eod = "当日结束前 / By end of day"
    case tomorrow = "公告次日 / Day after announcement", day = "仅到日期 / Day only"
    case window = "预告时段 / Time window", approximate = "大致时间 / Approximate timing"
    static func inText(_ text: String?) -> Hint? {
      guard let s = text?.lowercased() else { return nil }
      func has(_ pattern: String) -> Bool { s.range(of: pattern, options: .regularExpression) != nil }
      if has(#"\beod\b|end[ -]of[ -](?:the[ -])?day|当天结束|日终"#) { return .eod }
      if has(#"\b(by|before|until|deadline|no later than)\b|不晚于|截止"#) { return .deadline }
      if has(#"\b(between|within|through|window)\b|\bfrom\s+(?:\d|noon|midnight)|\d\s*(?:am|pm)?(?:\s*(?:utc|gmt|pst|pdt|pt))?\s*(?:[-–—~]|\bto\b)\s*(?:\d|noon|midnight)|区间|时段"#) { return .window }
      if has(#"\btomorrow\b|明天|次日"#) { return .tomorrow }
      if has(#"\b(today|tonight|morning|afternoon|evening|weekend)\b|今天|今晚"#) { return .day }
      if has(#"\b(around|about|approx\w*|roughly|after|later|soon|sometime|maybe|hopefully|aim\w*)\b|左右|大约"#) { return .approximate }
      return nil
    }
  }

  private static func hasClockMention(_ text: String?) -> Bool {
    guard let text, !text.isEmpty else { return false }
    let pattern = #"(?i)(?:\b([0-9]{1,2})(?::([0-9]{2}))?\s*(am|pm)\b|\b([0-9]{1,2}):([0-9]{2})(?:\s*(UTC|GMT|PST|PDT|PT))?\b|[0-9]{1,2}\s*[点时](?:\s*[0-9]{1,2}\s*分?)?)"#
    return text.range(of: pattern, options: .regularExpression) != nil
  }

  // Codex has no precision field. AGY can label normalized prose (even “tomorrow”) datetime.
  // Corroborate a point against a simple, zoned clock in a reset-related clause of the original post.
  private static func confirmsClock(_ date: Date, text: String, published: Date?, defaultZone: TimeZone? = nil) -> Bool {
    // “tomorrow at 4 PM PT” 有时刻，但 “tomorrow around 4 PM” 仍只是估计。
    let relative = #"(?i)\b(today|tomorrow)\b"#
    let withoutDay = text.replacingOccurrences(of: relative, with: " ", options: .regularExpression)
    guard Hint.inText(withoutDay) == nil else { return false }
    let clauses = text.components(separatedBy: CharacterSet(charactersIn: ".!?\n;"))
    let resetClauses = clauses.filter { $0.range(of: #"(?i)\breset(?:s|ting)?\b"#, options: .regularExpression) != nil }
    guard !resetClauses.isEmpty else { return false }
    let clockPattern = #"(?i)\bat\s+([0-9]{1,2})(?::([0-9]{2}))?(?:\s*(am|pm))?(?:\s+(UTC|GMT|PST|PDT|PT))?\b"#
    guard let re = try? NSRegularExpression(pattern: clockPattern) else { return false }
    var matched: (clause: String, match: NSTextCheckingResult)?
    for clause in resetClauses {
      let ns = clause as NSString
      let hits = re.matches(in: clause, range: NSRange(location: 0, length: ns.length))
      if hits.count > 1 { return false }
      if let hit = hits.first {
        if matched != nil { return false }
        matched = (clause, hit)
      }
    }
    guard let found = matched else { return false }
    let ns = found.clause as NSString, m = found.match
    func group(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i)) }
    guard var hour = group(1).flatMap(Int.init), let minute = Int(group(2) ?? "0"), minute < 60 else { return false }
    if let meridiem = group(3)?.lowercased() {
      guard (1...12).contains(hour) else { return false }
      hour = hour % 12 + (meridiem == "pm" ? 12 : 0)
    } else if group(2) == nil || hour > 23 { return false }
    guard let zone = zone(group(4)?.uppercased()) ?? defaultZone else { return false }
    var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
    if text.range(of: relative, options: .regularExpression) != nil {
      let lowered = found.clause.lowercased()
      let hasTomorrow = lowered.range(of: #"\btomorrow\b"#, options: .regularExpression) != nil
      let hasToday = lowered.range(of: #"\btoday\b"#, options: .regularExpression) != nil
      guard let published, hasTomorrow != hasToday,
            let day = calendar.date(byAdding: .day, value: hasTomorrow ? 1 : 0, to: published),
            calendar.isDate(date, inSameDayAs: day) else { return false }
    }
    let clock = calendar.dateComponents(in: zone, from: date)
    return clock.hour == hour && clock.minute == minute && clock.second == 0 && date.timeIntervalSince1970.rounded(.down) == date.timeIntervalSince1970
  }
  private static func zone(_ name: String?) -> TimeZone? {
    switch name {
    case "PT": return TimeZone(identifier: "America/Los_Angeles")
    case "PST": return TimeZone(secondsFromGMT: -8 * 3600)
    case "PDT": return TimeZone(secondsFromGMT: -7 * 3600)
    case let name?: return TimeZone(identifier: name)
    case nil: return nil
    }
  }
  private static func isCivilDayWindow(_ start: Date, _ end: Date, in zone: TimeZone) -> Bool {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
    guard let day = cal.dateInterval(of: .day, for: start) else { return false }
    return abs(start.timeIntervalSince(day.start)) < 1 && abs(end.timeIntervalSince(day.end)) < 1
  }
  // A pending slot with neither bound nor point may still describe a new announcement. Do not
  // keep re-arming undated posts indefinitely. This display policy does not create an event time.
  private static func recentlyAnnounced(_ date: Date?, now: Date) -> Bool {
    guard let date else { return false }
    return date <= now && now.timeIntervalSince(date) < 24 * 3600
  }

  // https://codex-resets.com/api/openapi.json — snake_case; watch has no source post ID field.
  private struct Codex: Decodable {
    struct Record: Decodable {
      let id, reset_type: String
      let announced_at: Stamp
      let source: Source
      let text: String?
      func signal(_ kind: QuotaKind) throws -> QuotaSignal {
        let scope: QuotaScope
        switch reset_type {
        case "regular": scope = .automatic
        case "banked": scope = .credit
        default: throw Invalid("reset_type")
        }
        return QuotaSignal(id: try identifier(id), kind: kind, scope: scope, publishedAt: announced_at.date,
                           sourceURL: link(source.url, hosts: postHosts + ["codex-resets.com"]))
      }
    }
    struct Schedule: Decodable {
      struct Plan: Decodable { let status: String; let scheduled_for: Slot<Stamp> }
      let record: Record, plan: Plan
      init(from decoder: Decoder) throws { record = try Record(from: decoder); plan = try Plan(from: decoder) }
    }
    struct Watch: Decodable {
      let level, forecast_window: String
      let observed_at, expires_at: Stamp
      let source: Source
    }
    struct Payload: Decodable { let latest_reset: Slot<Record>, scheduled_reset: Slot<Schedule>, active_watch: Slot<Watch> }
    struct Meta: Decodable { let api_version: String; let generated_at: Stamp }
    let data: Payload, meta: Meta?

    func snapshot(_ now: Date) throws -> QuotaSnapshot {
      guard meta == nil || meta?.api_version == "v1" else { throw Invalid("api_version") }
      var signals: [QuotaSignal] = []
      if let r = data.latest_reset.value {
        guard r.announced_at.date <= now else { throw Invalid("latest_reset.announced_at") }
        var completed = try r.signal(.completed)
        completed.exactAt = r.announced_at.date
        signals.append(completed)
      }
      if let s = data.scheduled_reset.value {
        guard s.plan.status == "scheduled", s.record.announced_at.date <= now else { throw Invalid("scheduled_reset") }
        var signal = try s.record.signal(.scheduled)
        let point = s.plan.scheduled_for.value?.date
        if s.record.id != data.latest_reset.value?.id,
           point.map({ $0 > now }) ?? recentlyAnnounced(signal.publishedAt, now: now) {
          let rawText = s.record.text ?? ""
          if let point, confirmsClock(point, text: rawText, published: signal.publishedAt) {
            signal.exactAt = point
          } else {
            let hint = Hint.inText(s.record.text)
            signal.timing = hint?.rawValue ?? unconfirmed
            if let point {
              signal.estimatedAt = point
              signal.dateOnly = (hint == .eod || hint == .tomorrow || hint == .day || (hint == .deadline && !hasClockMention(rawText)))
            }
            // 明说「截至 / EOD」才保留为窗口上限，不触发精确时刻提醒。
            if hint == .eod || hint == .deadline { signal.endsAt = point }
          }
          signals.append(signal)
        }
      }
      if let w = data.active_watch.value {
        let start = w.observed_at.date, end = w.expires_at.date
        guard ["strong", "elevated"].contains(w.level), start <= now, start < end else { throw Invalid("active_watch") }
        if end > now {
          let url = link(w.source.url, hosts: postHosts + ["codex-resets.com"])
          let label = w.forecast_window.trimmingCharacters(in: .whitespacesAndNewlines)
          signals.append(QuotaSignal(id: "watch-\(Int64(start.timeIntervalSince1970 * 1000))", kind: .forecast,
            scope: .unspecified, publishedAt: start, estimatedAt: end, dateOnly: false, startsAt: start, endsAt: end,
            timing: !label.isEmpty && label.count <= 80 && !label.contains(where: \.isNewline) ? label : nil, sourceURL: url))
        }
      }
      let fresh = meta.map { (-120...3600).contains(now.timeIntervalSince($0.generated_at.date)) } ?? false
      return QuotaSnapshot(checkedAt: now, signals: signals, isCurrent: fresh)
    }
  }

  // https://agyreset.com/openapi/v1/openapi.json — currentTime is *query* time, not monitor health.
  private struct AGY: Decodable {
    struct Window: Decodable { let startAt, endAt: Stamp }
    struct Models: Decodable {
      let modelScope: String?, modelIds: [String]?
      var names: [String] {
        switch modelScope {
        case "gemini": return ["Gemini"]
        case "third_party": return ["第三方模型 / Third-party models"]
        case "all_models": return ["全部模型 / All models"]
        case "named": return modelIds ?? []
        default: return []
        }
      }
    }
    struct Record: Decodable {
      let id, kind, resetType: String
      let signalId, detailUrl, text: String?
      let announcedAt, effectiveAt, completedAt: Stamp?
      let schedulePrecision, scheduleBasis, scheduleConstraint, scheduleTimingSource, scheduleTimezone, scheduleState: String?
      let scheduleWindow: Window?
      let completionRecordId, fulfillmentOrigin: String?
      let relatedRecordIds: [String]?
      let source: Source, scope: Models?
      func signal(_ kind: QuotaKind) throws -> QuotaSignal {
        let scopeType: QuotaScope
        switch resetType {
        case "banked": scopeType = .credit
        case "global", "global_and_banked": scopeType = .automatic // Includes an automatic reset; not credit-only.
        default: throw Invalid("resetType")
        }
        let sourceID = try identifier(id)
        return QuotaSignal(id: try identifier(signalId ?? sourceID), kind: kind, scope: scopeType, publishedAt: announcedAt?.date,
          sourceURL: link(source.url, hosts: postHosts) ?? link(detailUrl, hosts: ["agyreset.com"]), models: scope?.names ?? [])
      }

      func pending(now: Date, timeZone: String?) throws -> QuotaSignal? {
        guard kind == "reset_scheduled" else { throw Invalid("nextScheduled.kind") }
        if scheduleState == "elapsed" || scheduleState == "fulfilled" || completedAt != nil || completionRecordId != nil || fulfillmentOrigin != nil { return nil }
        guard scheduleState == "pending" else { throw Invalid("nextScheduled.scheduleState") }
        guard announcedAt.map({ $0.date <= now }) ?? true else { throw Invalid("nextScheduled.announcedAt") }
        let inferred = scheduleBasis == "contextual_inference"
        var s = try signal(inferred ? .forecast : .scheduled)
        let hint = Hint.inText(text), deadline = scheduleConstraint == "deadline"
        let tz = zone(scheduleTimezone ?? timeZone)
        s.timing = deadline ? Hint.deadline.rawValue : (hint?.rawValue ?? unconfirmed)
        if let w = scheduleWindow {
          let start = w.startAt.date, end = w.endAt.date
          guard start <= end else { throw Invalid("scheduleWindow order") }
          if start < end { // An already-open window stays usable even if effectiveAt is in the past.
            guard end > now else { return nil }
            let isDateWindow = schedulePrecision == "date" || (tz.map { isCivilDayWindow(start, end, in: $0) } ?? false)
            s.startsAt = start; s.endsAt = end
            s.estimatedAt = effectiveAt?.date ?? start
            s.dateOnly = isDateWindow
            if !deadline && hint == nil { s.timing = isDateWindow ? Hint.day.rawValue : Hint.window.rawValue }
            return s
          }
        }
        let point = scheduleWindow?.endAt.date ?? effectiveAt?.date
        guard let point else { return recentlyAnnounced(s.publishedAt, now: now) ? s : nil }
        if deadline { // A zero-width deadline is an upper bound; never extend it to a later day.
          guard point > now else { return nil }
          s.endsAt = point
          s.estimatedAt = point
          s.dateOnly = (schedulePrecision == "date" || hint == .eod || !hasClockMention(text))
          return s
        }
        if schedulePrecision == "datetime", scheduleBasis == "explicit", scheduleTimingSource == "explicit",
           scheduleConstraint == nil, effectiveAt == nil || effectiveAt?.date == point {
          let rawText = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
          let confirmed = rawText.isEmpty || confirmsClock(point, text: rawText, published: s.publishedAt, defaultZone: tz)
          if confirmed {
            guard point > now else { return nil }
            s.exactAt = point; s.timing = nil; return s
          }
        }
        // Date precision is a civil day, not an instant. For “tomorrow” also check that the
        // normalized point really lands on the day after the post in the source timezone.
        if let tz {
          var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
          let tomorrow = announcedAt.flatMap { cal.date(byAdding: .day, value: 1, to: $0.date) }
          let dayAfterPost = hint == .tomorrow && tomorrow.map { cal.isDate($0, inSameDayAs: point) } == true
          let dayOnlyText = (hint == .tomorrow || hint == .day) && !hasClockMention(text)
          if (schedulePrecision == "date" || dayAfterPost || dayOnlyText), let day = cal.dateInterval(of: .day, for: point) {
            guard day.end > now else { return nil }
            s.startsAt = day.start; s.endsAt = day.end
            s.estimatedAt = point
            s.dateOnly = true
            if hint == nil { s.timing = Hint.day.rawValue }
            return s
          }
        } else if schedulePrecision == "date" {
          guard point > now else { return nil }
          s.estimatedAt = point
          s.dateOnly = true
          if hint == nil { s.timing = Hint.day.rawValue }
          return s
        }
        guard point > now else { return nil }
        s.estimatedAt = point
        s.dateOnly = (hint == .eod || hint == .tomorrow || hint == .day) && !hasClockMention(text)
        return s
      }
    }
    struct Payload: Decodable {
      let currentTime: Stamp, timeZone: String?
      let latestGlobal, latestBanked, nextScheduled: Slot<Record>
    }
    let ok: Bool, data: Payload
    func snapshot(_ now: Date) throws -> QuotaSnapshot {
      guard ok else { throw Invalid("ok") }
      var signals: [QuotaSignal] = [], seen = Set<String>(), fulfilled = Set<String>()
      for (slot, allowed) in [(data.latestGlobal, ["global", "global_and_banked"]), (data.latestBanked, ["banked", "global_and_banked"])] {
        guard let r = slot.value else { continue }
        guard r.kind == "reset_completed", allowed.contains(r.resetType) else { throw Invalid("latest completion") }
        var s = try r.signal(.completed)
        s.exactAt = r.completedAt?.date ?? r.effectiveAt?.date ?? r.announcedAt?.date
        guard [s.publishedAt, s.exactAt].compactMap({ $0 }).allSatisfy({ $0 <= now }) else { throw Invalid("future completion") }
        fulfilled.formUnion([r.id, s.id] + (r.relatedRecordIds ?? []))
        if seen.insert(s.id).inserted { signals.append(s) }
      }
      if let r = data.nextScheduled.value, !fulfilled.contains(r.id), !fulfilled.contains(r.signalId ?? r.id),
         let s = try r.pending(now: now, timeZone: data.timeZone) { signals.append(s) }
      let fresh = (-120...3600).contains(now.timeIntervalSince(data.currentTime.date))
      return QuotaSnapshot(checkedAt: now, signals: signals, isCurrent: fresh)
    }
  }

  // https://claude-resets.com/llms.txt — dates belong to public posts.
  // Neither post dates nor credit expirations are upcoming reset schedules.
  private struct ClaudeCatalog: Decodable {
    struct Event: Decodable {
      let id, kind, verification: String
      let date: Stamp
      let resetType, scope, url: String?
      let usableUntil: Stamp?
    }
    struct Claude: Decodable { let events: [Event] }
    struct Providers: Decodable { let claude: Claude }
    struct Detector: Decodable { let status: String }
    struct Meta: Decodable { let detector: Detector }
    let providers: Providers
    let meta: Meta

    func snapshot(_ now: Date) throws -> QuotaSnapshot {
      var records: [QuotaSignal] = []
      var seen = Set<String>()
      for event in providers.claude.events where event.kind == "reset" && event.verification == "curated" {
        let id = try identifier(event.id)
        guard event.date.date <= now, seen.insert(id).inserted else { continue }
        let scope: QuotaScope
        switch event.resetType {
        case nil: scope = .automatic
        case "banked": scope = .credit
        default: throw Invalid("Claude resetType")
        }
        let audience = event.scope?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let audience, audience.count > 120 || audience.contains(where: \.isNewline) {
          throw Invalid("Claude scope")
        }
        records.append(QuotaSignal(id: id, kind: .completed, scope: scope, publishedAt: event.date.date,
          sourceURL: link(event.url, hosts: postHosts), audience: audience,
          creditExpiresAt: scope == .credit ? event.usableUntil?.date : nil))
      }
      guard !records.isEmpty else { throw Invalid("Claude reset history") }
      return QuotaSnapshot(checkedAt: now, signals: records, isCurrent: meta.detector.status == "fresh")
    }
  }

  private struct CodexHistory: Decodable {
    let data: [Codex.Record]
    func signals(_ now: Date) throws -> [QuotaSignal] {
      var out: [QuotaSignal] = [], seen = Set<String>()
      for r in data where r.announced_at.date <= now {
        var s = try r.signal(.completed)
        s.exactAt = r.announced_at.date
        if seen.insert(s.id).inserted { out.append(s) }
      }
      return out
    }
  }

  private struct AGYHistory: Decodable {
    struct Page: Decodable { let items: [AGY.Record] }
    let ok: Bool, data: Page
    func signals(_ now: Date) throws -> [QuotaSignal] {
      guard ok else { throw Invalid("ok") }
      var out: [QuotaSignal] = [], seen = Set<String>()
      for r in data.items where r.kind == "reset_completed" {
        var s = try r.signal(.completed)
        s.exactAt = r.completedAt?.date ?? r.effectiveAt?.date ?? r.announcedAt?.date
        guard [s.publishedAt, s.exactAt].compactMap({ $0 }).allSatisfy({ $0 <= now }) else { continue }
        if seen.insert(s.id).inserted { out.append(s) }
      }
      return out
    }
  }
}
