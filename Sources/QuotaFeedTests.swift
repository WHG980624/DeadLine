import Foundation

/// Offline fixtures: public wire keys, short synthetic announcements, fixed UTC clock. No HTTP.
enum QuotaFeedTests {
  private typealias Row = [String: Any]
  private typealias Check = (Bool, String) throws -> Void
  private static let null = NSNull()
  private static let now = Date(timeIntervalSince1970: 1_796_572_800) // 2026-12-06 16:00 UTC
  private static let query = "2026-12-06T16:00:00.000Z", posted = "2026-12-05T22:05:13.000Z"
  private static let start = "2026-12-06T08:00:00.000Z", point = "2026-12-06T19:00:00.000Z", end = "2026-12-07T08:00:00.000Z"
  private static let post = "https://x.com/_mohansolo/status/2129336314948681895"
  private static let codexPost = "https://x.com/thsottiaux/status/2128395632465576043"

  static func run(_ check: (Bool, String) throws -> Void) throws {
    try envelopes(check); try codexCases(check); try statusCases(check); try claudeCases(check); try historyCases(check); try displayCases(check)
    try rolloverCases(check)
  }
  private static func decode(_ feed: QuotaFeed, _ row: Row) throws -> QuotaSnapshot {
    try QuotaFeeds.decode(JSONSerialization.data(withJSONObject: row), for: feed, now: now)
  }
  private static func rejects(_ feed: QuotaFeed, _ row: Row) -> Bool {
    do { _ = try decode(feed, row); return false } catch { return true }
  }
  private static func codex(_ latest: Any = null, plan: Any = null, watch: Any = null) -> Row {
    ["data": ["latest_reset": latest, "scheduled_reset": plan, "active_watch": watch],
     "meta": ["api_version": "v1", "generated_at": query]]
  }
  private static func status(_ global: Any = null, banked: Any = null, plan: Any = null) -> Row {
    ["ok": true, "data": ["currentTime": query, "timeZone": "America/Los_Angeles",
                          "latestGlobal": global, "latestBanked": banked, "nextScheduled": plan]]
  }
  private static func envelopes(_ check: Check) throws {
    let c = try decode(.codex, codex()), a = try decode(.agyStatus, status())
    try check([c, a].allSatisfy { $0.checkedAt == now && $0.isCurrent && $0.signals.isEmpty }, "完整且显式为 null 的状态响应可以清排期")
    for (feed, envelope, required) in [(QuotaFeed.codex, codex(), ["latest_reset", "scheduled_reset", "active_watch"]),
                                      (.agyStatus, status(), ["latestGlobal", "latestBanked", "nextScheduled", "currentTime"])] {
      for key in required {
        var body = envelope, data = body["data"] as! Row
        data.removeValue(forKey: key); body["data"] = data
        try check(rejects(feed, body), "缺失 \(feed.rawValue).\(key) 不得清排期")
      }
      try check(rejects(feed, [:]) && rejects(feed, ["data": [:]]) && rejects(feed, ["error": "unavailable"]), "\(feed.rawValue) 未知或错误 envelope 不可用")
    }
    var oldCodex = codex(); oldCodex["meta"] = ["api_version": "v1", "generated_at": posted]
    var oldAGY = status(); var oldData = oldAGY["data"] as! Row; oldData["currentTime"] = posted; oldAGY["data"] = oldData
    try check(try !decode(.codex, oldCodex).isCurrent && !decode(.agyStatus, oldAGY).isCurrent, "HTTP 成功但上游返回旧快照时不激活过时提醒")
    var failure = status(); failure["ok"] = false
    try check(rejects(.agyStatus, failure) && rejects(.agyStatus, status(plan: [:])) && rejects(.codex, codex(plan: [:])), "失败标记和损坏的非空排期不是成功的空结果")
    for bad: Any in [true, 24, 179_650_831_300 as Int64, "1796508313000000", "2026-12-05", "2026-02-31T10:00:00Z", "2026-12-05T22:05:13Zextra"] as [Any] {
      let row: Row = ["id": "1", "reset_type": "regular", "announced_at": bad, "source": ["type": "x_post", "url": codexPost]]
      try check(rejects(.codex, codex(row)), "无效时间戳格式被拒绝：\(bad)")
    }
    for bad in ["http://x.com/p", "file:///etc/hosts", "//x.com/p", "https://user@x.com/p", "https://x.com.evil.invalid/p", "https://127.0.0.1/p", "https://x.com:8443/p"] {
      let row: Row = ["id": "1", "reset_type": "regular", "announced_at": posted, "source": ["type": "x_post", "url": bad]]
      let signals = try decode(.codex, codex(row)).signals
      try check(signals.count == 1 && signals[0].sourceURL == nil, "不安全的来源链接不传给 UI：\(bad)")
    }
  }

  private static func codexCases(_ check: Check) throws {
    let latest: Row = ["id": "2125853628250599730", "reset_type": "banked", "announced_at": "2026-12-06T06:05:13.125+08:00",
                       "source": ["type": "x_post", "url": "https://x.com/thsottiaux/status/2125853628250599730"]]
    var plan: Row = ["id": "planned", "status": "scheduled", "reset_type": "regular", "announced_at": posted, "scheduled_for": point,
                     "text": "Reset at 11 AM PT.", "source": ["type": "x_post", "url": codexPost]]
    var watch: Row = ["level": "strong", "observed_at": 1_796_569_200, "expires_at": 1_796_583_600_000 as Int64,
                      "forecast_window": "Next few hours", "source": ["type": "observed", "url": "https://codex-resets.com/zh-CN"]]
    let both = try decode(.codex, codex(latest, plan: plan, watch: watch))
    let credit = both.signals.first { $0.kind == .completed }, scheduled = both.signals.first { $0.kind == .scheduled }
    let forecast = both.signals.first { $0.kind == .forecast }
    let expectedLatest = Date(timeIntervalSince1970: 1_796_508_313.125)
    try check(both.signals.count == 3 && credit?.scope == .credit && credit?.exactAt == expectedLatest && credit?.publishedAt == expectedLatest, "Codex 历史重置时间直接对应网站公布时间，支持毫秒和时区偏移")
    try check(scheduled?.scope == .automatic && scheduled?.exactAt == now.addingTimeInterval(3 * 3600) && scheduled?.sourceURL?.absoluteString == codexPost, "明确的 Codex 太平洋时钟与 scheduled_for 一致才给精确时刻")
    try check(forecast?.startsAt == now.addingTimeInterval(-3600) && forecast?.endsAt == scheduled?.exactAt && forecast?.exactAt == nil && forecast?.estimatedAt == scheduled?.exactAt && forecast?.timing == "Next few hours", "社区 watch 保留有效期和大致时间，不是正式排期")
    try check(try decode(.codex, codex(watch: watch)).signals.first?.id == forecast?.id, "watch 身份不依赖抓取时间或其他记录")
    for wording in ["Reset by EOD.", "Reset tomorrow.", "Reset between 11 AM and noon PT.", "Reset at 11 AM PT–noon PT.", "Reset at 11 AM UTC.", "Review at 11 AM PT. Reset pending."] {
      plan["text"] = wording
      let s = try decode(.codex, codex(plan: plan)).signals.first
      try check(s?.kind == .scheduled && s?.exactAt == nil && s?.estimatedAt == now.addingTimeInterval(3 * 3600) && s?.timing != wording, "非精确表述保留大致时间而非精确倒计时：\(wording)")
    }
    plan["text"] = "Reset around 11 AM PT."
    let approxClock = try decode(.codex, codex(plan: plan)).signals.first
    try check(approxClock?.exactAt == nil && approxClock?.estimatedAt == now.addingTimeInterval(3 * 3600) && approxClock?.dateOnly == false, "带具体时刻的大致消息保留到分钟")
    plan["text"] = "Reset tomorrow."
    let approxDay = try decode(.codex, codex(plan: plan)).signals.first
    try check(approxDay?.exactAt == nil && approxDay?.estimatedAt == now.addingTimeInterval(3 * 3600) && approxDay?.dateOnly == true, "无具体时刻的大致消息仅保留到日期")
    plan["text"] = "Global reset tomorrow at 11 AM PT."
    try check(try decode(.codex, codex(plan: plan)).signals.first?.exactAt == now.addingTimeInterval(3 * 3600), "次日明确时钟和日期与来源均相符时支持半小时前提醒")
    plan["text"] = "Resetting Codex quota on Dec 6 at 11 AM PT!"
    try check(try decode(.codex, codex(plan: plan)).signals.first?.exactAt == now.addingTimeInterval(3 * 3600), "带日期的自然英文重置公告也能识别确定时刻")
    plan["text"] = "Global reset today at 11 AM PT."
    try check(try decode(.codex, codex(plan: plan)).signals.first?.exactAt == nil, "即使时钟相符，公布日期不符也不误生成倒计时")
    plan["text"] = "Reset by EOD."
    let eod = try decode(.codex, codex(plan: plan)).signals.first
    try check(eod?.endsAt == now.addingTimeInterval(3 * 3600) && eod?.exactAt == nil && eod?.dateOnly == true, "Codex 的 EOD 只作大概日期，没有半小时倒计时")
    plan["scheduled_for"] = query; watch["expires_at"] = query
    try check(try decode(.codex, codex(plan: plan, watch: watch)).signals.isEmpty, "到期的排期与 watch 都不冒充未来或完成")
    plan["scheduled_for"] = null; plan["reset_type"] = "banked"
    let undated = try decode(.codex, codex(plan: plan)).signals.first
    try check(undated?.kind == .scheduled && undated?.scope == .credit && undated?.exactAt == nil && undated?.estimatedAt == nil, "新近但无执行时刻的发券预告保持发券属性")
    plan["announced_at"] = "2026-11-01T12:00:00Z"
    try check(try decode(.codex, codex(plan: plan)).signals.isEmpty, "无界且陈旧的预告不因重新抓取而变成未来")
  }

  private static func agyPlan() -> Row {
    ["id": "p1", "signalId": "sig-plan", "kind": "reset_scheduled", "resetType": "global", "announcedAt": posted,
     "effectiveAt": point, "scheduleWindow": ["startAt": point, "endAt": point], "scheduleState": "pending",
     "schedulePrecision": "datetime", "scheduleBasis": "explicit", "scheduleConstraint": null, "scheduleTimingSource": "explicit",
     "text": "Reset at 19:00 UTC.", "source": ["origin": "x", "url": post], "scope": ["modelScope": "named", "modelIds": ["neon"]]]
  }
  private static func statusCases(_ check: Check) throws {
    let detail = "https://agyreset.com/history/1796508313000?event=2129336314948681895"
    var record: Row = ["id": "2129336314948681895", "signalId": "stable", "kind": "reset_completed", "resetType": "global_and_banked",
                       "announcedAt": posted, "effectiveAt": null, "source": ["origin": "x", "url": post], "detailUrl": detail,
                       "scope": ["modelScope": "gemini", "modelIds": []]]
    var p = agyPlan()
    let mixed = try decode(.agyStatus, status(record, banked: record, plan: p))
    let h = mixed.signals.first { $0.kind == .completed }, s = mixed.signals.first { $0.kind == .scheduled }
    try check(mixed.signals.count == 2 && h?.id == "stable" && h?.scope == .automatic && h?.exactAt == Date(timeIntervalSince1970: 1_796_508_313) && h?.models == ["Gemini"] && h?.sourceURL?.absoluteString == post, "两槽的 global_and_banked 去重，历史重置时间直接对应 agyreset.com 公布时间")
    try check(s?.id == "sig-plan" && s?.models == ["neon"] && s?.exactAt == now.addingTimeInterval(10800), "明确的 AGY 待执行时刻和具名模型")
    record["source"] = ["origin": "operator", "url": null]; record["resetType"] = "banked"; record["announcedAt"] = null
    record["completedAt"] = posted; p["resetType"] = "banked"
    let banked = try decode(.agyStatus, status(banked: record, plan: p)).signals
    try check(banked.count == 2 && banked.allSatisfy { $0.scope == .credit } && banked.first?.sourceURL?.absoluteString == detail && banked.first?.publishedAt == nil && banked.first?.exactAt == Date(timeIntervalSince1970: 1_796_508_313), "手动完成取 detailUrl；仅发券不会成为自动重置（包括预告）")

    p = agyPlan(); p["effectiveAt"] = start; p["scheduleWindow"] = ["startAt": start, "endAt": end]
    let open = try decode(.agyStatus, status(plan: p)).signals.first
    try check(open?.exactAt == nil && open?.startsAt == now.addingTimeInterval(-8 * 3600) && open?.endsAt == now.addingTimeInterval(16 * 3600) && open?.dateOnly == true, "覆盖整日的窗口标记为仅到日期的大致时间")
    p["scheduleWindow"] = ["startAt": end, "endAt": start]
    try check(rejects(.agyStatus, status(plan: p)), "倒置窗口不是合法的空排期")
    p["scheduleWindow"] = ["startAt": start, "endAt": query]
    try check(try decode(.agyStatus, status(plan: p)).signals.isEmpty, "已结束窗口不是未来，也不是完成证据")
    p["scheduleWindow"] = ["startAt": start, "endAt": start]; p["text"] = "Reset tomorrow."
    let tomorrow = try decode(.agyStatus, status(plan: p)).signals.first
    try check(tomorrow?.exactAt == nil && tomorrow?.startsAt == open?.startsAt && tomorrow?.endsAt == open?.endsAt && tomorrow?.dateOnly == true, "AGY 文档反例：tomorrow 即使标 datetime 且两端相等，也只显示大概日期")
    p = agyPlan(); p["scheduleConstraint"] = "deadline"; p["text"] = "Reset by EOD."
    let bound = try decode(.agyStatus, status(plan: p)).signals.first
    try check(bound?.exactAt == nil && bound?.startsAt == nil && bound?.endsAt == s?.exactAt && bound?.dateOnly == true, "EOD deadline 仅为大概日期而非精确时刻")
    p["text"] = "Reset by 19:00 UTC."
    let clockBound = try decode(.agyStatus, status(plan: p)).signals.first
    try check(clockBound?.exactAt == nil && clockBound?.endsAt == s?.exactAt && clockBound?.estimatedAt == s?.exactAt && clockBound?.dateOnly == false, "带时刻的 deadline 保留到具体时间的大致提示")
    p["schedulePrecision"] = "date"; p["scheduleWindow"] = ["startAt": start, "endAt": start]
    try check(try decode(.agyStatus, status(plan: p)).signals.isEmpty, "过去的单点 deadline 不延长到次日")
    for (key, value) in [("scheduleTimingSource", "fallback"), ("scheduleBasis", "contextual_inference"), ("schedulePrecision", "date")] {
      p = agyPlan(); p[key] = value
      let approximate = try decode(.agyStatus, status(plan: p)).signals.first
      try check(approximate != nil && approximate?.exactAt == nil && approximate?.estimatedAt != nil && (key != "scheduleBasis" || approximate?.kind == .forecast) && (key != "schedulePrecision" || approximate?.dateOnly == true), "\(value) 作为大概时间而非精确预告")
    }
    p = agyPlan(); p["text"] = null
    let structuredExplicit = try decode(.agyStatus, status(plan: p)).signals.first
    try check(structuredExplicit?.kind == .scheduled && structuredExplicit?.exactAt == now.addingTimeInterval(10800), "关联网站显式标注 explicit datetime 且无冲突文本时直接采用确定时间")
    p["text"] = "Going to reset at 19:00 UTC."
    try check(try decode(.agyStatus, status(plan: p)).signals.first?.exactAt == now.addingTimeInterval(10800), "普通不定式 to 不会把有明确时钟的预告误作范围")
    for state in ["elapsed", "fulfilled"] {
      p = agyPlan(); p["scheduleState"] = state
      try check(try decode(.agyStatus, status(plan: p)).signals.isEmpty, "\(state) 即使时间在未来也不是待执行")
    }
    p = agyPlan(); p["scheduleState"] = "unknown"
    try check(rejects(.agyStatus, status(plan: p)), "状态未知的 nextScheduled 不可清空缓存")
    record["relatedRecordIds"] = ["p1"]
    try check(try decode(.agyStatus, status(banked: record, plan: agyPlan())).signals.map(\.kind) == [.completed], "已有明确履约关联的排期不可再次预告")
  }

  private static func historyCases(_ check: Check) throws {
    let codexHistoryPayload: Row = [
      "data": [
        ["id": "2128395632465576043", "reset_type": "regular", "announced_at": "2026-12-03T07:47:17.000Z",
         "source": ["type": "x_post", "url": codexPost]],
        ["id": "observed-2114588174249071102", "reset_type": "regular", "announced_at": "2026-10-26T07:00:00.000Z",
         "source": ["type": "observed"]],
        ["id": "2125853628250599730", "reset_type": "banked", "announced_at": "2026-11-26T07:26:16.000Z",
         "source": ["type": "x_post", "url": codexPost]]
      ]
    ]
    let codexHist = try QuotaFeeds.decodeHistory(JSONSerialization.data(withJSONObject: codexHistoryPayload), for: .codex, now: now)
    let codexStatusSnap = try decode(.codex, codex(["id": "2128395632465576043", "reset_type": "regular", "announced_at": "2026-12-03T07:47:17.000Z", "source": ["type": "x_post", "url": codexPost]]))
    let codexMerged = QuotaFeeds.mergeHistory(codexHist, into: codexStatusSnap)
    try check(codexHist.count == 3 && codexMerged.signals.count == 3 && codexMerged.signals.allSatisfy { $0.kind == .completed && $0.exactAt != nil }, "Codex 历史记录解析（含 observed 与 banked）并与最新状态去重合并")

    let agyHistoryPayload: Row = [
      "ok": true,
      "data": [
        "items": [
          ["id": "2129336314948681895", "signalId": "sig-latest", "kind": "reset_completed", "resetType": "global",
           "announcedAt": posted, "effectiveAt": null, "completedAt": null,
           "source": ["origin": "x", "url": post], "scope": ["modelScope": "gemini", "modelIds": []]],
          ["id": "manual:2124968695445553600", "signalId": "manual:2124968695445553600", "kind": "reset_completed", "resetType": "global",
           "announcedAt": null, "effectiveAt": "2026-11-23T20:49:00.000Z", "completedAt": "2026-11-23T20:49:00.000Z",
           "source": ["origin": "operator", "url": null], "scope": ["modelScope": "unknown", "modelIds": []]]
        ]
      ]
    ]
    let agyHist = try QuotaFeeds.decodeHistory(JSONSerialization.data(withJSONObject: agyHistoryPayload), for: .agyStatus, now: now)
    let agyLatest: Row = ["id": "2129336314948681895", "signalId": "sig-latest", "kind": "reset_completed", "resetType": "global",
                          "announcedAt": posted, "effectiveAt": null, "source": ["origin": "x", "url": post], "scope": ["modelScope": "gemini", "modelIds": []]]
    let agyMerged = QuotaFeeds.mergeHistory(agyHist, into: try decode(.agyStatus, status(agyLatest)))
    try check(agyHist.count == 2 && agyMerged.signals.count == 2 && agyMerged.signals.allSatisfy { $0.exactAt != nil }, "Antigravity 历史记录解析（含手动记录）并与最新状态去重合并")
    let stalePlan = QuotaSignal(id: "sig-latest", kind: .scheduled, scope: .automatic, exactAt: now.addingTimeInterval(600))
    let resolved = QuotaFeeds.mergeHistory(agyHist, into: QuotaSnapshot(checkedAt: now, signals: [stalePlan]))
    try check(resolved.signals == agyHist, "确认完成的额外重置优先于同一事件的旧预告")
  }

  private static func claudeCases(_ check: Check) throws {
    func catalog(_ events: [Row], status: String = "fresh") -> Row {
      ["providers": ["claude": ["events": events], "codex": ["events": [["kind": "ignored"]]]],
       "meta": ["detector": ["status": status]]]
    }
    let reset: Row = ["id": "a", "kind": "reset", "verification": "curated", "date": posted,
                      "scope": "all", "url": "https://x.com/ClaudeDevs/status/1"]
    let banked: Row = ["id": "b", "kind": "reset", "verification": "curated", "resetType": "banked",
                       "date": start, "scope": "Pro + Max", "usableUntil": end]
    let policy: Row = ["id": "c", "kind": "policy", "verification": "curated", "date": query]
    let provisional: Row = ["id": "d", "kind": "reset", "verification": "provisional", "date": query]
    let future: Row = ["id": "e", "kind": "reset", "verification": "curated", "date": point]
    let snapshot = try decode(.claude, catalog([banked, reset, policy, provisional, reset, future]))
    try check(snapshot.isCurrent && snapshot.signals.map(\.id) == ["b", "a"] && snapshot.signals.allSatisfy {
      $0.kind == .completed && $0.publishedAt != nil && $0.exactAt == nil
    }, "Claude 只读取已核实的公开重置公告，去重并排除政策、未核实和未来记录")
    let latest = snapshot.signals.first
    try check(latest?.scope == .credit && latest?.creditExpiresAt == Shixu.parseDate("2026-12-07T08:00:00Z")
      && latest?.audienceLabel(.en) == "Pro + Max", "Claude 重置券保留适用范围和到期时间，绝不生成自动排期")
    try check(snapshot.signals.last?.scope == .automatic && snapshot.signals.last?.audienceLabel(.zhHans) == "所有用户"
      && snapshot.signals.last?.sourceURL?.host == "x.com", "Claude 普通公告的适用范围和原始链接")
    var unknown = reset; unknown["resetType"] = "unknown"
    try check(rejects(.claude, catalog([unknown])) && rejects(.claude, catalog([])) && rejects(.claude, ["providers": [:]]),
              "Claude 来源缺失或返回异常时不以空记录覆盖上次缓存")
    try check(try !decode(.claude, catalog([reset], status: "stale")).isCurrent, "Claude 监测延迟时不推送")
    try check(QuotaFeed.claude.endpoint.query == "provider=claude" && QuotaFeed.claude.historyEndpoint == nil,
              "Claude 一次只读取此平台的公告和历史")
  }

  private static func displayCases(_ check: Check) throws {
    let zh = AppLanguage.zhHans, en = AppLanguage.en
    let bj = Shixu.beijing, zhLocale = Locale(identifier: "zh_CN"), enLocale = Locale(identifier: "en_US_POSIX")
    // 2026-12-08 15:48 Beijing == 2026-12-08T07:48:00Z
    let target = ISO8601DateFormatter().date(from: "2026-12-08T07:48:00Z")!
    let noneZH = QuotaDisplay.upcomingText(nil, loading: false, hasSnapshot: true, now: now, lang: zh, zone: bj, locale: zhLocale)
    let noneEN = QuotaDisplay.upcomingText(nil, loading: false, hasSnapshot: true, now: now, lang: en, zone: bj, locale: enLocale)
    try check(noneZH == "未发布" && noneEN == "Not announced", "尚未公布下次额外重置时显示「未发布」")

    let exactSignal = QuotaSignal(id: "e", kind: .scheduled, scope: .automatic, exactAt: target)
    let exactZH = QuotaDisplay.upcomingText(exactSignal, loading: false, hasSnapshot: true, now: now, lang: zh, zone: bj, locale: zhLocale)
    try check(exactZH == "12月8日 15:48", "确定时间直接展示具体时刻")

    let approxTimeSignal = QuotaSignal(id: "at", kind: .scheduled, scope: .automatic, estimatedAt: target, dateOnly: false)
    let approxTimeZH = QuotaDisplay.upcomingText(approxTimeSignal, loading: false, hasSnapshot: true, now: now, lang: zh, zone: bj, locale: zhLocale)
    try check(approxTimeZH == "大概是 12月8日 15:48", "大概具体时间展示「大概是 M月d日 HH:mm」")

    let approxDateSignal = QuotaSignal(id: "ad", kind: .scheduled, scope: .automatic, estimatedAt: target, dateOnly: true)
    let approxDateZH = QuotaDisplay.upcomingText(approxDateSignal, loading: false, hasSnapshot: true, now: now, lang: zh, zone: bj, locale: zhLocale)
    try check(approxDateZH == "大概是 12月8日", "大概日期展示「大概是 M月d日」")

    func timing(_ signal: QuotaSignal?) -> QuotaDisplay.Timing {
      QuotaDisplay.timing(signal, loading: false, hasSnapshot: true, now: now, lang: zh, zone: bj, locale: zhLocale)
    }
    try check(timing(exactSignal).precision == .exact && timing(approxDateSignal).precision == .estimate
      && timing(approxDateSignal).value == "12月8日" && timing(nil).precision == .unknown,
      "卡片区分已确认时刻、预计日期和未公布状态")
    var window = QuotaSignal(id: "w", kind: .forecast, scope: .unspecified,
                             startsAt: target, endsAt: target.addingTimeInterval(3600))
    try check(timing(window).clockRange == "15:48–16:48" && timing(window).day == target, "同日时间段的日期和起止时刻分别显示")
    window.endsAt = Shixu.parseDate("2027-01-01T00:00:00Z")
    try check(timing(window).clockRange == nil && timing(window).value == "12月8日 15:48 至 2027年1月1日 08:00",
              "跨年时间段保留完整日期与年份")

    let codexLast = QuotaSignal(id: "c", kind: .completed, scope: .automatic, exactAt: ISO8601DateFormatter().date(from: "2026-12-03T07:47:17Z")!)
    let agyLast = QuotaSignal(id: "a", kind: .completed, scope: .automatic, exactAt: ISO8601DateFormatter().date(from: "2026-12-05T22:05:13Z")!)
    try check(QuotaDisplay.completedText(codexLast, now: now, lang: zh, zone: bj, locale: zhLocale) == "12月3日 15:47", "Codex 上次重置时间与 codex-resets.com 一致")
    try check(QuotaDisplay.completedText(agyLast, now: now, lang: zh, zone: bj, locale: zhLocale) == "12月6日 06:05", "Antigravity 上次重置时间与 agyreset.com 一致")
  }

  private static func rolloverCases(_ check: Check) throws {
    let midnight = Shixu.parseDate("2026-12-29T16:00:00Z")! // Midnight in Beijing
    let morning = Shixu.parseDate("2026-12-28T21:11:06Z")!
    let prior = QuotaSignal(id: "prior", kind: .completed, scope: .automatic, exactAt: morning.addingTimeInterval(-86400))
    let reset = QuotaSignal(id: "reset", kind: .completed, scope: .automatic, exactAt: morning)
    let post = QuotaSignal(id: "post", kind: .completed, scope: .automatic, publishedAt: midnight.addingTimeInterval(-60))
    let coupon = QuotaSignal(id: "coupon", kind: .completed, scope: .credit, publishedAt: morning.addingTimeInterval(90))
    let overdue = QuotaSignal(id: "elapsed", kind: .scheduled, scope: .automatic, exactAt: morning)
    let forecast = QuotaSignal(id: "watch", kind: .forecast, scope: .automatic, estimatedAt: morning)
    let next = QuotaSignal(id: "next", kind: .scheduled, scope: .automatic, exactAt: midnight.addingTimeInterval(60))
    let fixture = [reset, next, prior, coupon, overdue, forecast, post]
    func records(_ at: Date, _ zone: TimeZone = Shixu.beijing) -> QuotaDisplay.Records {
      QuotaDisplay.records(fixture, now: at, zone: zone)
    }
    try check(records(morning).today == [reset] && records(morning).history == [prior], "已确认的额外重置当日置顶，未来公告不抢占")
    let lastSecond = records(midnight.addingTimeInterval(-1))
    try check(lastSecond.today == [post, reset] && lastSecond.history == [prior] && lastSecond.issuedToday == [coupon],
              "同日多次重置按时间置顶至 23:59:59，含 Claude 公告，重置券单列")
    let after = records(midnight)
    try check(after.today.isEmpty && after.issuedToday.isEmpty && after.history == [post, coupon, reset, prior],
              "本地午夜直接归入历史，不等下一次网络请求，不重复计数")
    try check(records(midnight, TimeZone(secondsFromGMT: 0)!).today == [post], "切换时区按当地自然日重新分组")
    let other = QuotaDisplay.records([overdue, next, forecast, coupon], now: midnight.addingTimeInterval(-5), zone: Shixu.beijing)
    try check(other.today.isEmpty && other.history.isEmpty && other.issuedToday == [coupon], "重置券、预测和到点的预告均不能单独触发「已重置」")
    let dst = TimeZone(identifier: "America/Los_Angeles")!
    let short = QuotaTracking.day(containing: Shixu.parseDate("2026-03-08T12:00:00Z")!, zone: dst)
    let long = QuotaTracking.day(containing: Shixu.parseDate("2026-11-01T12:00:00Z")!, zone: dst)
    try check(short?.duration == 23 * 3600 && long?.duration == 25 * 3600, "夏令时切换日也在当地午夜归档")
  }
}
