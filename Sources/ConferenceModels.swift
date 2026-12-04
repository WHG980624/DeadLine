// Preserve official dates, stage links, and stable IDs.
import Foundation

enum Shixu {

static let beijing = TimeZone(identifier: "Asia/Shanghai")!
static let isoParser = ISO8601DateFormatter()
static func parseDate(_ text: String) -> Date? { isoParser.date(from: text) }
static func dateText(_ date: Date, _ format: String = "MM.dd HH:mm", timeZone: TimeZone = beijing, locale: Locale = Locale(identifier: "zh_CN")) -> String {
    let f = DateFormatter(); f.locale = locale; f.timeZone = timeZone; f.dateFormat = format
    return f.string(from: date)
}

struct Milestone: Codable, Identifiable, Hashable {
    var id: String; var title: String; var due: String; var original: String
    var date: Date? { parseDate(due) }
}
struct SubmissionStage: Codable, Identifiable, Hashable {
    var id: String
    var label: String
    var milestoneID: String?
    var note: String
}
struct Conference: Codable, Identifiable, Hashable {
    var id: String; var name: String; var year: Int; var field: String; var meeting: String
    var source: String; var note: String; var milestones: [Milestone]; var closed: Bool?
    var submissionStages: [SubmissionStage]?
    var quickNote: String?
    var track: String?
    var displayName: String { "\(name) \(year)" }

    func applyingEdits(_ draft: Self, from original: Self) throws -> Self {
        var edited = self
        if draft.name != original.name { edited.name = draft.name }
        if draft.year != original.year { edited.year = draft.year }
        if draft.field != original.field { edited.field = draft.field }
        if draft.source != original.source { edited.source = draft.source }
        if draft.meeting != original.meeting { edited.meeting = draft.meeting }
        if draft.note != original.note { edited.note = draft.note }
        if draft.track != original.track { edited.track = draft.track }
        if draft.milestones != original.milestones {
            guard milestones == original.milestones else {
                throw DataError.invalid("截稿日期已更新。请重新打开编辑窗口，再修改截止阶段。")
            }
            edited.milestones = draft.milestones
            edited.submissionStages = resolvedSubmissionStages(edited)
            edited.closed = nil
        }
        return edited
    }
}
struct Catalog: Codable {
    var version: Int; var verifiedOn: String; var rankingSource: String; var rankingEdition: String?; var conferences: [Conference]
    func validate() throws {
        guard version == 1, conferences.count <= 200,
              Set(conferences.map(\.id)).count == conferences.count,
              dateOnlyIsValid(verifiedOn) else { throw DataError.invalid("会议文件格式或核验日期不正确") }
        var ids = Set<String>()
        for c in conferences {
            let validSource = c.source.isEmpty || (URL(string: c.source)?.scheme == "https" && URL(string: c.source)?.host != nil)
            guard !c.id.isEmpty, !c.name.isEmpty, c.name.count <= 80, c.year >= 2020, c.year <= 2100,
                  validSource,
                  c.milestones.count <= 30 else { throw DataError.invalid("会议资料不完整：\(c.name)") }
            if let stages=c.submissionStages {
                guard Set(stages.map(\.id)).count == stages.count else { throw DataError.invalid("投稿阶段 ID 重复") }
                for stage in stages {
                    guard ["abstract","paper","supplement"].contains(stage.id), !stage.label.isEmpty,
                          stage.milestoneID == nil || c.milestones.contains(where:{$0.id == stage.milestoneID}) else {
                        throw DataError.invalid("投稿阶段引用无效：\(c.name)")
                    }
                }
            }
            for m in c.milestones {
                guard !m.id.isEmpty, ids.insert(m.id).inserted, !m.title.isEmpty, m.date != nil else {
                    throw DataError.invalid("日期无效或节点 ID 重复：\(m.title)")
                }
            }
        }
    }
}
static func dateOnlyIsValid(_ s: String) -> Bool {
    let f = DateFormatter(); f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
    guard let d = f.date(from:s) else { return false }; return f.string(from:d) == s
}
enum DataError: LocalizedError { case invalid(String); var errorDescription: String? { if case .invalid(let s) = self { return s }; return nil } }
struct PersonalTask: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var title: String; var due: Date; var note: String = ""; var done: Bool = false
}
struct Preferences: Codable {
    var tasks: [PersonalTask] = []
    var completed: Set<String> = []
    var muted: Set<String> = []
    var notifications = false
    var reminderDays: [Int] = [7,3,1]
    var pinned = false
    var compact = false
    var presentationVersion: Int? = 2
}
struct DeadlineItem: Identifiable {
    var id: String; var title: String; var subtitle: String; var due: Date; var original: String
    var conferenceID: String?; var done: Bool; var muted: Bool
    var isPersonal: Bool { conferenceID == nil }
}
static func deadlines(_ catalog: Catalog, _ prefs: Preferences) -> [DeadlineItem] {
    var result = catalog.conferences.flatMap { c in
        c.milestones.compactMap { m -> DeadlineItem? in
            guard let d = m.date else { return nil }
            return DeadlineItem(id:m.id, title:c.displayName, subtitle:m.title, due:d, original:m.original,
                                conferenceID:c.id, done:prefs.completed.contains(m.id), muted:prefs.muted.contains(c.id))
        }
    }
    result += prefs.tasks.map { DeadlineItem(id:$0.id, title:$0.title, subtitle:"个人任务", due:$0.due,
                                            original:"北京时间 UTC+8", conferenceID:nil, done:$0.done, muted:false) }
    return result.sorted { $0.due == $1.due ? $0.id < $1.id : $0.due < $1.due }
}
static func withinYear(_ d: Date, from now: Date) -> Bool {
    var c = Calendar(identifier:.gregorian); c.timeZone = beijing
    return d >= now && d <= c.date(byAdding:.year,value:1,to:now)!
}

enum Page: String, CaseIterable {
    case dates = "会议时间"
    case annual = "年度会议"
}
enum TimingGroup: Int, CaseIterable {
    case upcoming, pending, past
    var title: String {
        switch self {
        case .upcoming: return "即将截止"
        case .pending: return "截稿待公布"
        case .past: return "投稿已截止"
        }
    }
    func title(lang: AppLanguage) -> String {
        switch self {
        case .upcoming: return lang.isChinese ? "即将截止" : "Upcoming"
        case .pending: return lang.isChinese ? "待公布" : "Pending"
        case .past: return lang.isChinese ? "已截止" : "Closed"
        }
    }
}
struct ConferenceTiming: Identifiable {
    let conference: Conference
    let group: TimingGroup
    let milestone: Milestone?
    let date: Date?
    var id: String { conference.id }
}
static func conferenceTimeline(_ catalog: Catalog, now: Date) -> [ConferenceTiming] {
    let cutoff = now.addingTimeInterval(-30 * 86400)
    let entries: [ConferenceTiming] = catalog.conferences.compactMap { conference in
        var dated: [(milestone: Milestone, date: Date)] = []
        for milestone in conference.milestones {
            if let date = milestone.date { dated.append((milestone, date)) }
        }
        dated.sort { left, right in
            if left.date == right.date { return left.milestone.id < right.milestone.id }
            return left.date < right.date
        }
        if let upcoming = dated.first(where: { $0.date > now }) {
            return ConferenceTiming(conference: conference, group: .upcoming, milestone: upcoming.milestone, date: upcoming.date)
        }
        if conference.closed != true {
            let stages = resolvedSubmissionStages(conference)
            let paper = stages.first { $0.id == "paper" }
            if paper?.milestoneID == nil && (paper != nil || stages.contains { $0.id == "abstract" && $0.milestoneID != nil }) {
                return ConferenceTiming(conference: conference, group: .pending, milestone: nil, date: nil)
            }
        }
        let last = dated.last
        if let last, last.date <= cutoff { return nil }
        return ConferenceTiming(conference: conference, group: last != nil || conference.closed == true ? .past : .pending,
                                milestone: last?.milestone, date: last?.date)
    }
    return entries.sorted { left, right in
        if left.group != right.group { return left.group.rawValue < right.group.rawValue }
        if let first = left.date, let second = right.date, first != second {
            return left.group == .past ? first > second : first < second
        }
        if (left.date == nil) != (right.date == nil) { return left.date != nil }
        if left.conference.year != right.conference.year { return left.conference.year < right.conference.year }
        if left.conference.name != right.conference.name { return left.conference.name < right.conference.name }
        return left.id < right.id
    }
}
private static let submissionDefinitions = [
    (id: "abstract", label: "摘要 / 注册", keywords: ["摘要", "注册", "abstract", "registration", "reg."]),
    (id: "paper", label: "全文", keywords: ["全文", "ARR", "full paper", "full-paper", "paper"]),
    (id: "supplement", label: "补充材料", keywords: ["补充", "supplement", "supplementary"])
]

static func resolvedSubmissionStages(_ c: Conference) -> [SubmissionStage] {
    let milestoneIDs = Set(c.milestones.map(\.id))
    var stages = (c.submissionStages ?? []).filter { $0.milestoneID.map(milestoneIDs.contains) ?? true }
    var linked = Set(stages.compactMap(\.milestoneID))
    for (id, label, keywords) in submissionDefinitions {
        let existing = stages.firstIndex { $0.id == id }
        if let existing, stages[existing].milestoneID != nil { continue }
        guard let match = c.milestones.first(where: { m in
            !linked.contains(m.id) && keywords.contains { m.title.localizedCaseInsensitiveContains($0) }
        }) else { continue }
        if let existing {
            stages[existing].milestoneID = match.id
            stages[existing].note = ""
        } else {
            stages.append(.init(id: id, label: label, milestoneID: match.id, note: ""))
        }
        linked.insert(match.id)
    }
    return stages
}

static func stagesForConference(_ c: Conference) -> [SubmissionStage] {
    let resolved = resolvedSubmissionStages(c)
    let stages = c.submissionStages == nil ? submissionDefinitions.map { definition in
        resolved.first { $0.id == definition.id } ??
            SubmissionStage(id: definition.id, label: definition.label, note: "未公布独立截止时间")
    } : resolved
    let linked = Set(stages.compactMap(\.milestoneID))
    return stages + c.milestones.filter { !linked.contains($0.id) }.map {
        SubmissionStage(id: $0.id, label: $0.title, milestoneID: $0.id, note: "")
    }
}

static func countdown(_ date: Date, now: Date, lang: AppLanguage = .zhHans) -> (String, String) {
    let seconds = date.timeIntervalSince(now)
    guard seconds > 0 else { return (lang.isChinese ? "已截止" : "Closed", "") }
    let mins = max(1, Int(ceil(seconds / 60)))
    if mins < 60 { return lang.isChinese ? ("\(mins)", "分钟") : ("\(mins)m", "") }
    let hours = mins / 60
    if hours < 48 {
        return lang.isChinese
            ? ("\(hours)", "小时 \(mins % 60) 分")
            : ("\(hours)h", "\(mins % 60)m")
    }
    return lang.isChinese
        ? ("\(hours / 24)", "天 \(hours % 24) 小时")
        : ("\(hours / 24)d", "\(hours % 24)h")
}
static func compactCountdown(_ d: Date, now: Date, lang: AppLanguage = .zhHans) -> String {
    let diff = d.timeIntervalSince(now)
    if diff <= 0 { return lang.isChinese ? "已截止" : "Closed" }
    if diff < 3600 {
        let m = max(1, Int(ceil(diff / 60)))
        return lang.isChinese ? "\(m) 分钟" : "\(m)m"
    }
    if diff < 172800 {
        let h = Int(diff / 3600)
        return lang.isChinese ? "\(h) 小时" : "\(h)h"
    }
    let days = Int(ceil(diff / 86400))
    return lang.isChinese ? "\(days) 天" : "\(days)d"
}
struct ReminderPlan { var id: String; var item: DeadlineItem; var fire: Date; var label: String }
static func reminderPlans(items:[DeadlineItem], days:[Int], now:Date) -> [ReminderPlan] {
    var plans:[ReminderPlan] = []
    for item in items where !item.done && !item.muted && withinYear(item.due,from:now) {
        let offsets = Array(Set(days.filter { $0 > 0 && $0 <= 365 })).sorted().map { ($0 * 86400,"\($0) 天") } + [(3600,"1 小时"),(0,"现在")]
        for (seconds,label) in offsets {
            let fire = item.due.addingTimeInterval(-Double(seconds))
            if fire > now.addingTimeInterval(1) { plans.append(ReminderPlan(id:"deadline.\(item.id).\(seconds)",item:item,fire:fire,label:label)) }
        }
    }
    return Array(plans.sorted { $0.fire < $1.fire }.prefix(60))
}
static func icsEscape(_ s:String) -> String { s.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\r",with:"").replacingOccurrences(of:"\n",with:"\\n").replacingOccurrences(of:";",with:"\\;").replacingOccurrences(of:",",with:"\\,") }
static func foldICS(_ s:String) -> String {
    var lines:[String] = []; var line = ""; var bytes = 0
    for ch in s { let piece = String(ch); let n = piece.utf8.count
        if bytes + n > 73 { lines.append(line); line = " "; bytes = 1 }; line += piece; bytes += n
    }; lines.append(line); return lines.joined(separator:"\r\n")
}
static func exportICS(
    _ items: [DeadlineItem],
    now: Date,
    lang: AppLanguage = .zhHans,
    timeZone: TimeZone = beijing,
    tzLabel: String? = nil
) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
    let locale = lang.isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US_POSIX")
    let zoneName = tzLabel ?? (lang.isChinese ? "北京时间" : (timeZone.abbreviation() ?? timeZone.identifier))
    let calName = lang.isChinese ? "DeadLine 会议" : "DeadLine Conferences"
    let alarmDesc = lang.isChinese ? "截止提醒" : "Deadline Reminder"
    var lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//DeadLine//Academic Deadlines//\(lang.isChinese ? "ZH" : "EN")",
        "CALSCALE:GREGORIAN",
        "X-WR-CALNAME:\(icsEscape(calName))"
    ]
    for item in items where !item.done && !item.muted && withinYear(item.due, from: now) {
        let stageTitle = L10n.milestoneTitle(item.subtitle, lang: lang)
        let localStr = dateText(item.due, "yyyy.MM.dd HH:mm", timeZone: timeZone, locale: locale)
        let desc = lang.isChinese
            ? "\(zoneName) \(localStr)；官方原时区 \(item.original)"
            : "\(zoneName) \(localStr); Official: \(item.original)"
        lines += [
            "BEGIN:VEVENT",
            "UID:\(item.id)@shixu.local",
            "DTSTAMP:\(f.string(from: now))",
            "DTSTART:\(f.string(from: item.due))",
            "DTEND:\(f.string(from: item.due.addingTimeInterval(60)))",
            "SUMMARY:\(icsEscape(item.title + " · " + stageTitle))",
            "DESCRIPTION:\(icsEscape(desc))",
            "BEGIN:VALARM",
            "ACTION:DISPLAY",
            "DESCRIPTION:\(icsEscape(alarmDesc))",
            "TRIGGER:-P1D",
            "END:VALARM",
            "END:VEVENT"
        ]
    }
    return (lines + ["END:VCALENDAR"]).map(foldICS).joined(separator: "\r\n") + "\r\n"
}


}

// CCFDDL publishes local wall-clock times; only its submission fields feed reminders.
enum CCFDDL {
  static let endpoint = URL(string: "https://ccfddl.com/conference/initial.json")!

  struct Rank: Codable, Hashable {
    let ccf: String?
    let core: String?
    let thcpl: String?
  }
  struct Feed: Codable { let conferences: [Series] }
  struct Series: Codable, Hashable {
    let title: String
    let description: String?
    let sub: String?
    let rank: Rank?
    let confs: [Edition]
  }
  struct Edition: Codable, Hashable {
    let year: Int
    let link: String?
    let timezone: String?
    let date: String?
    let place: String?
    let timeline: [Timeline]
  }
  struct Timeline: Codable, Hashable {
    let abstract_deadline: String?
    let deadline: String?
    let comment: String?
  }

  struct DomainInfo: Identifiable, Hashable {
    let code: String
    let shortTitle: String
    let fullTitle: String
    let shortTitleEn: String
    let fullTitleEn: String
    var id: String { code }
    func shortTitle(lang: AppLanguage) -> String { lang.isChinese ? shortTitle : shortTitleEn }
    func fullTitle(lang: AppLanguage) -> String { lang.isChinese ? fullTitle : fullTitleEn }
  }

  static let domains: [DomainInfo] = [
    .init(code: "AI", shortTitle: "AI", fullTitle: "人工智能", shortTitleEn: "AI", fullTitleEn: "Artificial Intelligence"),
    .init(code: "DS", shortTitle: "体系结构", fullTitle: "体系结构", shortTitleEn: "Systems", fullTitleEn: "Computer Architecture"),
    .init(code: "NW", shortTitle: "网络", fullTitle: "计算机网络", shortTitleEn: "Network", fullTitleEn: "Computer Networks"),
    .init(code: "SC", shortTitle: "安全", fullTitle: "网络与安全", shortTitleEn: "Security", fullTitleEn: "Security & Privacy"),
    .init(code: "SE", shortTitle: "软工", fullTitle: "软件工程", shortTitleEn: "SE", fullTitleEn: "Software Engineering"),
    .init(code: "DB", shortTitle: "数据库", fullTitle: "数据库 / 挖掘", shortTitleEn: "DB / DM", fullTitleEn: "Databases & Data Mining"),
    .init(code: "CT", shortTitle: "理论", fullTitle: "计算理论", shortTitleEn: "Theory", fullTitleEn: "Computer Theory"),
    .init(code: "CG", shortTitle: "图形", fullTitle: "图形 / 多媒体", shortTitleEn: "Graphics", fullTitleEn: "Graphics & Multimedia"),
    .init(code: "HI", shortTitle: "交互", fullTitle: "人机交互", shortTitleEn: "HCI", fullTitleEn: "Human-Computer Interaction"),
    .init(code: "MX", shortTitle: "交叉", fullTitle: "交叉 / 综合", shortTitleEn: "Interdisc.", fullTitleEn: "Interdisciplinary")
  ]

  static func domainFullTitle(_ code: String?, lang: AppLanguage = .zhHans) -> String {
    guard let code = code?.uppercased() else { return "" }
    return domains.first(where: { $0.code == code })?.fullTitle(lang: lang) ?? code
  }

  static func domainShortTitle(_ code: String?, lang: AppLanguage = .zhHans) -> String {
    guard let code = code?.uppercased() else { return "" }
    return domains.first(where: { $0.code == code })?.shortTitle(lang: lang) ?? code
  }

  static func seriesKey(_ title: String) -> String {
    title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  struct DirectoryItem: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let sub: String
    let fieldName: String
    let shortFieldName: String
    let ccfRank: String
    let nextDeadline: Date?
    let nextYear: Int?
    let series: Series
  }

  struct TrackOption: Identifiable, Hashable {
    let id: String
    let label: String
    let paperDate: Date?
    let abstractDate: Date?
  }

  private enum Stage: String, CaseIterable {
    case paper, abstract
    var title: String { self == .paper ? "全文截稿" : "摘要 / 注册" }
  }
  private struct Deadline {
    let date: Date
    let original: String
  }
  private struct ParsedTimelineRow {
    let key: String
    let label: String
    let dates: [Stage: Deadline]
  }

  static func downloadWithRawData() async throws -> (Feed, Data) {
    var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.httpShouldHandleCookies = false
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
          http.url?.scheme == "https", http.url?.host == endpoint.host, data.count <= 2_000_000 else {
      throw AppError.invalid("未能读取 CCFDDL 会议资料")
    }
    let feed = try JSONDecoder().decode(Feed.self, from: data)
    guard !feed.conferences.isEmpty else { throw AppError.invalid("CCFDDL 会议资料为空") }
    return (feed, data)
  }

  static func download() async throws -> Feed {
    try await downloadWithRawData().0
  }

  static func directoryItems(from feed: Feed, now: Date) -> [DirectoryItem] {
    var seen = Set<String>()
    var items: [DirectoryItem] = []
    for series in feed.conferences {
      let key = seriesKey(series.title)
      guard !key.isEmpty, seen.insert(key).inserted else { continue }
      let sub = (series.sub ?? "").uppercased()
      let ccf = (series.rank?.ccf ?? "N").uppercased()
      var bestFuture: (date: Date, year: Int)?
      var latestYear: Int?
      for edition in series.confs {
        if latestYear == nil || edition.year > latestYear! { latestYear = edition.year }
        let dates = deadlines(for: edition, now: now)
        let futureDates = dates.values.map(\.date).filter { $0 > now }
        if let earliest = futureDates.min() {
          if bestFuture == nil || earliest < bestFuture!.date {
            bestFuture = (earliest, edition.year)
          }
        }
      }
      items.append(DirectoryItem(
        id: key,
        title: series.title,
        description: series.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
        sub: sub,
        fieldName: domainFullTitle(sub),
        shortFieldName: domainShortTitle(sub),
        ccfRank: ["A", "B", "C"].contains(ccf) ? ccf : "N",
        nextDeadline: bestFuture?.date,
        nextYear: bestFuture?.year ?? latestYear,
        series: series
      ))
    }
    func rankOrder(_ rank: String) -> Int {
      switch rank { case "A": return 0; case "B": return 1; case "C": return 2; default: return 3 }
    }
    return items.sorted { left, right in
      if (left.nextDeadline != nil) != (right.nextDeadline != nil) { return left.nextDeadline != nil }
      if let ld = left.nextDeadline, let rd = right.nextDeadline, ld != rd { return ld < rd }
      let lr = rankOrder(left.ccfRank), rr = rankOrder(right.ccfRank)
      if lr != rr { return lr < rr }
      return left.title.localizedCaseInsensitiveCompare(right.title) == .orderedAscending
    }
  }

  static func makeConference(from series: Series, now: Date, existingIDs: Set<String> = []) -> Shixu.Conference {
    let key = seriesKey(series.title)
    var chosenEdition: Edition?
    var chosenDates: [Stage: Deadline] = [:]
    var bestFutureDate: Date?

    for edition in series.confs.sorted(by: { $0.year < $1.year }) where (2020...2100).contains(edition.year) {
      let dates = deadlines(for: edition, now: now)
      if let future = dates.values.map(\.date).filter({ $0 > now }).min() {
        if bestFutureDate == nil || future < bestFutureDate! {
          bestFutureDate = future
          chosenEdition = edition
          chosenDates = dates
        }
      }
    }
    if chosenEdition == nil {
      chosenEdition = series.confs
        .filter { (2020...2100).contains($0.year) }
        .max(by: { $0.year < $1.year })
      if let edition = chosenEdition {
        chosenDates = deadlines(for: edition, now: now)
      }
    }

    let currentYear = Calendar(identifier: .gregorian).component(.year, from: now)
    let year = chosenEdition?.year ?? max(2026, currentYear)
    let slug = key.map { ($0.isLetter || $0.isNumber) ? String($0) : "-" }.joined()
    var baseID = "ccfddl-\(slug)-\(year)"
    var suffix = 2
    while existingIDs.contains(baseID) {
      baseID = "ccfddl-\(slug)-\(year)-\(suffix)"
      suffix += 1
    }

    let source = chosenEdition?.link.flatMap(URL.init(string:)).flatMap { url in
      url.scheme == "https" && url.host != nil && url.user == nil ? url.absoluteString : nil
    } ?? ""
    let meeting = [chosenEdition?.date, chosenEdition?.place]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: " · ")
    let desc = series.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let note = desc.isEmpty ? "截稿日期来自 CCFDDL。" : desc
    var conference = Shixu.Conference(
      id: baseID,
      name: series.title,
      year: year,
      field: domainFullTitle(series.sub),
      meeting: meeting,
      source: source,
      note: note,
      milestones: []
    )
    if !chosenDates.isEmpty {
      apply(chosenDates, to: &conference)
    }
    conference.submissionStages = Shixu.resolvedSubmissionStages(conference)
    return conference
  }

  static func merge(_ feed: Feed, into catalog: Shixu.Catalog, now: Date) throws -> Shixu.Catalog {
    let tracked = Dictionary(grouping: catalog.conferences) { seriesKey($0.name) }
    let remote = Dictionary(grouping: feed.conferences) { seriesKey($0.title) }
    var result = catalog
    for name in tracked.keys.sorted() {
      guard let latest = tracked[name]?.max(by: { $0.year < $1.year }),
            let series = remote[name], series.count == 1 else { continue }
      let editions = Dictionary(grouping: series[0].confs, by: \.year)
      for year in editions.keys.sorted() {
        guard (2020...2100).contains(year), let rows = editions[year], rows.count == 1 else { continue }
        let edition = rows[0]
        let dates = deadlines(for: edition, now: now)
        guard !dates.isEmpty else { continue }
        let existing = result.conferences.indices.filter {
          seriesKey(result.conferences[$0].name) == name && result.conferences[$0].year == year
        }
        if existing.count == 1 {
          let preferred = result.conferences[existing[0]].track
          let targeted = deadlines(for: edition, now: now, preferredTrack: preferred)
          if !targeted.isEmpty {
            apply(targeted, to: &result.conferences[existing[0]])
          }
        } else if existing.isEmpty, year > latest.year, result.conferences.count < 200,
                  dates.values.contains(where: { $0.date > now }) {
          let source = edition.link.flatMap(URL.init(string:)).flatMap { url in
            url.scheme == "https" && url.host != nil && url.user == nil ? url.absoluteString : nil
          } ?? ""
          let meeting = [edition.date, edition.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
          let field = latest.field.isEmpty ? domainFullTitle(series[0].sub) : latest.field
          let slug = name.map { ($0.isLetter || $0.isNumber) ? String($0) : "-" }.joined()
          let existingIDs = Set(result.conferences.map(\.id))
          var newID = "ccfddl-\(slug)-\(year)"
          var suffix = 2
          while existingIDs.contains(newID) {
            newID = "ccfddl-\(slug)-\(year)-\(suffix)"
            suffix += 1
          }
          var conference = Shixu.Conference(id: newID, name: latest.name, year: year,
            field: field, meeting: meeting, source: source, note: "截稿日期来自 CCFDDL。", milestones: [])
          apply(dates, to: &conference)
          result.conferences.append(conference)
        }
      }
    }
    try result.validate()
    return result
  }

  static func trackOptions(for seriesTitle: String, year: Int, in feed: Feed?) -> [TrackOption] {
    guard let feed else { return [] }
    let key = seriesKey(seriesTitle)
    guard let series = feed.conferences.first(where: { seriesKey($0.title) == key }),
          let edition = series.confs.first(where: { $0.year == year }) else { return [] }
    let rows = parsedRows(for: edition)
    guard rows.count > 1 else { return [] }
    return rows.map { TrackOption(id: $0.key, label: $0.label, paperDate: $0.dates[.paper]?.date, abstractDate: $0.dates[.abstract]?.date) }
  }

  static func applySelectedTrack(_ track: String?, from feed: Feed?, to conference: inout Shixu.Conference, now: Date) {
    conference.track = track
    guard let feed else { return }
    let key = seriesKey(conference.name)
    guard let series = feed.conferences.first(where: { seriesKey($0.title) == key }),
          let edition = series.confs.first(where: { $0.year == conference.year }) else { return }
    let dates = deadlines(for: edition, now: now, preferredTrack: track)
    guard !dates.isEmpty else { return }
    apply(dates, to: &conference, clearMissingCCFDDLStages: true)
  }

  private static func parsedRows(for edition: Edition) -> [ParsedTimelineRow] {
    guard let label = edition.timezone?.trimmingCharacters(in: .whitespacesAndNewlines),
          let zone = timeZone(label) else { return [] }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = zone
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    formatter.isLenient = false

    func parse(_ rawOpt: String?, comment: String?) -> Deadline? {
      guard let raw = rawOpt?.trimmingCharacters(in: .whitespacesAndNewlines),
            let date = formatter.date(from: raw), formatter.string(from: date) == raw else { return nil }
      let trimmedComment = comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let orig = trimmedComment.isEmpty ? "\(raw) \(label) · CCFDDL" : "\(raw) \(label) · \(trimmedComment) · CCFDDL"
      return Deadline(date: date, original: orig)
    }

    var rows: [ParsedTimelineRow] = []
    var usedKeys: [String: Int] = [:]
    for (idx, timeline) in edition.timeline.enumerated() {
      var row: [Stage: Deadline] = [:]
      if let paper = parse(timeline.deadline, comment: timeline.comment) { row[.paper] = paper }
      if let abs = parse(timeline.abstract_deadline, comment: timeline.comment) { row[.abstract] = abs }
      if !row.isEmpty {
        let trimmedComment = timeline.comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let baseLabel = trimmedComment.isEmpty ? "Round \(idx + 1)" : trimmedComment
        let lowerKey = baseLabel.lowercased()
        let occurrence = (usedKeys[lowerKey] ?? 0) + 1
        usedKeys[lowerKey] = occurrence
        let uniqueLabel = occurrence == 1 ? baseLabel : "\(baseLabel) (\(occurrence))"
        rows.append(ParsedTimelineRow(key: uniqueLabel, label: uniqueLabel, dates: row))
      }
    }
    return rows
  }

  private static func deadlines(for edition: Edition, now: Date, preferredTrack: String? = nil) -> [Stage: Deadline] {
    let rows = parsedRows(for: edition)
    guard !rows.isEmpty else { return [:] }
    if let preferredTrack = preferredTrack?.trimmingCharacters(in: .whitespacesAndNewlines), !preferredTrack.isEmpty {
      if let match = rows.first(where: { $0.key.caseInsensitiveCompare(preferredTrack) == .orderedSame }) {
        return match.dates
      }
    }
    if rows.count == 1 { return rows[0].dates }

    // For multi-round / multi-track editions, pick the round with the earliest upcoming cutoff;
    // if all rounds have passed, pick the most recent round.
    let futureRows = rows.compactMap { row -> (Date, [Stage: Deadline])? in
      guard let earliest = row.dates.values.map(\.date).filter({ $0 > now }).min() else { return nil }
      return (earliest, row.dates)
    }
    if let best = futureRows.min(by: { $0.0 < $1.0 }) {
      return best.1
    }
    return rows.max { left, right in
      let ld = left.dates.values.map(\.date).max() ?? .distantPast
      let rd = right.dates.values.map(\.date).max() ?? .distantPast
      return ld < rd
    }?.dates ?? [:]
  }

  private static func timeZone(_ label: String) -> TimeZone? {
    switch label.uppercased() {
    case "AOE": return TimeZone(secondsFromGMT: -12 * 3600)
    case "PT": return TimeZone(identifier: "America/Los_Angeles")
    case "UTC", "GMT": return TimeZone(secondsFromGMT: 0)
    default: break
    }
    let upper = label.uppercased()
    if upper.hasPrefix("UTC+") || upper.hasPrefix("UTC-") || upper.hasPrefix("GMT+") || upper.hasPrefix("GMT-") {
      let offset = upper.dropFirst(3)
      let parts = offset.dropFirst().split(separator: ":", omittingEmptySubsequences: false)
      guard (1...2).contains(parts.count), let hours = Int(parts[0]), (0...14).contains(hours) else { return nil }
      let minutes = parts.count == 2 ? Int(parts[1]) : 0
      guard let minutes, (0...59).contains(minutes), hours < 14 || minutes == 0 else { return nil }
      return TimeZone(secondsFromGMT: (offset.first == "-" ? -1 : 1) * (hours * 3600 + minutes * 60))
    }
    return TimeZone(identifier: label)
  }

  private static func apply(_ dates: [Stage: Deadline], to conference: inout Shixu.Conference, clearMissingCCFDDLStages: Bool = false) {
    let iso = ISO8601DateFormatter()
    for stage in Stage.allCases {
      guard let deadline = dates[stage] else {
        if clearMissingCCFDDLStages {
          let ccfddlID = "\(conference.id)-ccfddl-\(stage.rawValue)"
          let removedIDs = Set(
            conference.milestones
              .filter { $0.id == ccfddlID || ($0.original.contains("CCFDDL") && stage == .abstract && Shixu.resolvedSubmissionStages(conference).first(where: { $0.id == stage.rawValue })?.milestoneID == $0.id) }
              .map(\.id)
          )
          if !removedIDs.isEmpty {
            conference.milestones.removeAll { removedIDs.contains($0.id) }
            if var explicit = conference.submissionStages {
              for idx in explicit.indices where explicit[idx].id == stage.rawValue {
                if let linked = explicit[idx].milestoneID, removedIDs.contains(linked) {
                  explicit[idx].milestoneID = nil
                  explicit[idx].note = "未公布独立截止时间"
                }
              }
              conference.submissionStages = explicit
            }
          }
        }
        continue
      }
      let stages = Shixu.resolvedSubmissionStages(conference)
      let paperID = stages.first(where: { $0.id == Stage.paper.rawValue })?.milestoneID
      let oldID = stages.first(where: { $0.id == stage.rawValue })?.milestoneID
      let id = (stage == .abstract && oldID == paperID ? nil : oldID)
        ?? "\(conference.id)-ccfddl-\(stage.rawValue)"
      let due = iso.string(from: deadline.date)
      if let index = conference.milestones.firstIndex(where: { $0.id == id }) {
        conference.milestones[index].due = due
        conference.milestones[index].original = deadline.original
      } else {
        conference.milestones.append(.init(id: id, title: stage.title, due: due, original: deadline.original))
      }
      if var explicit = conference.submissionStages {
        if let index = explicit.firstIndex(where: { $0.id == stage.rawValue }) {
          if explicit[index].milestoneID == nil { explicit[index].note = "" }
          explicit[index].milestoneID = id
        } else {
          explicit.append(.init(id: stage.rawValue, label: stage.title, milestoneID: id, note: ""))
        }
        conference.submissionStages = explicit
      }
    }
  }
}
