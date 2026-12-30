import Foundation

// A local, minimal view of the OpenReview API v2 objects visible to the author.
// Do not persist the raw responses, reviewer identities, comments, or review text.
enum ReviewPlatform: String, Codable, CaseIterable {
  case openReview = "OpenReview"
  case ieee = "IEEE"

  case cmt = "Microsoft CMT"
  case elsevier = "Elsevier"
  case springer = "Springer Nature"
  case taylor = "Taylor & Francis"
  case wiley = "Wiley"

  var key: String {
    switch self {
    case .openReview: return "openreview"
    case .ieee: return "ieee"
    case .cmt: return "cmt"
    case .elsevier: return "elsevier"
    case .springer: return "springer"
    case .taylor: return "taylor"
    case .wiley: return "wiley"
    }
  }

  var filename: String { key + ".json" }
  var experimental: Bool { self != .openReview && self != .ieee }
  static func matching(_ profile: String?) -> Self? {
    guard let profile else { return nil }
    return allCases.first { $0.accepts(profile) }
  }
  func accepts(_ account: String) -> Bool {
    if self == .openReview { return account.hasPrefix("~") && account.count > 1 }
    return account.hasPrefix(key + ":") && UUID(uuidString: String(account.dropFirst(key.count + 1))) != nil
  }
}

enum ReviewActivity: String, Codable {
  case submitted, underReview, review, metaReview, message, response, decision, withdrawn
  case rebuttal, revision, finalCopy, signIn, journalStatus

  func label(_ lang: AppLanguage) -> String {
    let zh = lang.isChinese
    switch self {
    case .submitted: return zh ? "已投稿" : "Submitted"
    case .underReview: return zh ? "审稿中" : "Under review"
    case .review: return zh ? "评审意见" : "Review"
    case .metaReview: return zh ? "综合评审" : "Meta-review"
    case .message: return zh ? "讨论回复" : "New comment"
    case .response: return zh ? "作者已回复" : "Author response"
    case .decision: return zh ? "审稿决定" : "Decision"
    case .withdrawn: return zh ? "已撤稿" : "Withdrawn"
    case .rebuttal: return zh ? "作者回复" : "Rebuttal"
    case .revision: return zh ? "返修" : "Revision"
    case .finalCopy: return zh ? "终稿" : "Camera-ready"
    case .journalStatus: return zh ? "稿件状态" : "Status"
    case .signIn: return zh ? "请重新登录" : "Sign in again"
    }
  }
}

struct ReviewEntry: Codable, Equatable, Identifiable {
  var id: String
  var kind: ReviewActivity
  var date: Date?
  var detail: String = ""
}

struct ReplyDeadline: Codable, Equatable {
  var kind: ReviewActivity
  var date: Date
  var start: Date?
  var setAfterAcceptance: Bool?
  var key: String { "\(kind.rawValue).\(Int(date.timeIntervalSince1970))" }

  func allottedDays(in zone: TimeZone) -> Int? {
    guard let start, start < date else { return nil }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: date)).day
    return days.flatMap { $0 > 0 ? $0 : nil }
  }
}

struct ReviewPaper: Codable, Equatable, Identifiable {
  let id: String
  var venue: String
  var domain: String
  var number: Int?
  var title: String
  var entries: [ReviewEntry]
  var tasks: [ReplyDeadline] = []
  var current = true
  var unread: ReviewActivity?
  var manual: ReplyDeadline?
  var completed: Set<String> = []
  var route = UUID()
  var manuscriptID: String?
  var dueNotice: String?
  var sourcePlatform: ReviewPlatform?
  var reviewProgress: ReviewProgress?
  var platform: ReviewPlatform { sourcePlatform ?? (manuscriptID != nil ? .ieee : .openReview) }
  var journal: Bool { platform != .openReview }
  var journalStatus: String? { entries.last(where: { $0.kind == .journalStatus })?.detail }
  var ieeeOutcome: String? {
    platform == .ieee ? journalStatus.flatMap(IEEEPortal.publicationOutcome) : nil
  }

  var shortName: String { venue + (number.map { " #\($0)" } ?? "") }
  var reviews: [ReviewEntry] { entries.filter { $0.kind == .review } }
  var decision: ReviewEntry? {
    if let status = ieeeOutcome ?? journalStatus {
      return IEEEPortal.isFinal(status) ? entries.last(where: { $0.kind == .journalStatus }) : nil
    }
    return entries.last { $0.kind == .decision || $0.kind == .withdrawn }
  }
  var link: URL {
    if platform == .cmt, let url = SubmissionPortal.conference(domain) { return url }
    if journal { return platform.portal }
    var url = URLComponents(string: "https://openreview.net/forum")!
    url.queryItems = [URLQueryItem(name: "id", value: id)]
    return url.url!
  }

  func manualDeadline(at now: Date) -> ReplyDeadline? {
    guard let manual else { return nil }
    guard ieeeOutcome != nil else { return manual }
    // Keep the original reminder in the record. A pre-acceptance revision
    // no longer needs an alert, but a final copy may still be due.
    return manual.date > now && (manual.kind == .finalCopy || manual.setAfterAcceptance == true) ? manual : nil
  }

  var pendingNotice: String? {
    guard current, let dueNotice else { return nil }
    if ieeeOutcome != nil && (completed.contains("final-notice." + dueNotice) || manual?.kind == .finalCopy || manual?.setAfterAcceptance == true) {
      return nil
    }
    return dueNotice
  }

  func deadline(at now: Date) -> ReplyDeadline? {
    if let manual = manualDeadline(at: now) { return manual }
    return current ? tasks.first { $0.date > now && !completed.contains($0.key) } : nil
  }

  func belongsInHistory(at now: Date, focus: UUID?) -> Bool {
    if ieeeOutcome != nil {
      return deadline(at: now) == nil && pendingNotice == nil
    }
    return unread == nil && route != focus && (!current || decision != nil) && deadline(at: now) == nil
  }

  func status(at now: Date, lang: AppLanguage) -> String {
    if let due = deadline(at: now) {
      if due.date <= now { return lang.isChinese ? "已到期" : "Past due" }
      return lang.isChinese ? "待" + (due.kind == .rebuttal ? "回复" : due.kind.label(lang)) : due.kind.label(lang)
    }
    if let status = journalStatus { return IEEEPortal.label(lang.isChinese ? ieeeOutcome ?? status : status, lang: lang) }
    if let result = decision {
      return result.detail.isEmpty ? result.kind.label(lang) : result.detail
    }
    if entries.last?.kind == .response { return ReviewActivity.response.label(lang) }
    if !reviews.isEmpty { return lang.isChinese ? "评审已出" : "Reviews available" }
    if entries.contains(where: { $0.kind == .underReview }) { return ReviewActivity.underReview.label(lang) }
    return ReviewActivity.submitted.label(lang)
  }

  // Compare by server IDs. A reordering, a hidden reply, or our own rebuttal isn't new feedback.
  func change(since old: Self, now: Date) -> ReviewActivity? {
    if journal, let status = journalStatus,
       status != old.journalStatus || manuscriptID != old.manuscriptID || dueNotice != old.dueNotice {
      return IEEEPortal.activity(ieeeOutcome ?? status)
    }
    if let current = reviewProgress, let prior = old.reviewProgress, current.changed(from: prior) { return .review }
    let changed = entries.filter { entry in
      guard let before = old.entries.first(where: { $0.id == entry.id }) else { return true }
      if entry.kind == .underReview || entry.id == id + "-decision" { return before.detail != entry.detail }
      return before.kind != entry.kind || before.detail != entry.detail || entry.date != before.date
    }
    for kind in [ReviewActivity.decision, .withdrawn, .metaReview, .review, .message, .underReview] {
      if changed.contains(where: { $0.kind == kind }) { return kind }
    }
    if let next = deadline(at: now), next != old.deadline(at: now) { return next.kind }
    return nil
  }
}

enum OpenReviewIssue: Error, Equatable {
  case signIn, verify, network, limited, malformed, storage, differentAccount, partial, authorPage
  func text(_ lang: AppLanguage, platform: ReviewPlatform = .openReview) -> String {
    let zh = lang.isChinese
    switch self {
    case .authorPage: return platform.instructions(zh: zh)
    case .signIn where platform == .elsevier: return zh ? "请在 Elsevier 官网重新查询稿件。" : "Look up this manuscript again on Elsevier."
    case .signIn: return zh ? "请在 \(platform.rawValue) 重新登录，恢复自动同步。" : "Sign in again to resume syncing."
    case .verify: return zh ? "请在 \(platform.rawValue) 官网完成验证，再同步。" : "Complete verification on \(platform.rawValue) and sync again."
    case .network: return zh ? "暂时无法连接 \(platform.rawValue)，请稍后重试。" : "Can't reach \(platform.rawValue). Please retry."
    case .limited: return zh ? "\(platform.rawValue) 请求受限，请稍后再试。" : "\(platform.rawValue) rate limit reached. Try later."
    case .malformed: return zh ? "无法确认官网返回的数据，已保留原记录。" : "Couldn't verify the response. Saved data was kept."
    case .storage: return zh ? "投稿记录读写失败，原文件已保留。" : "Can't read or save submissions. Original data kept."
    case .differentAccount: return zh ? "此账号与本机记录不符。请登录原账号，或先断开连接。" : "Account mismatch. Use your original account or disconnect first."
    case .partial: return zh ? "部分记录或期限未能核实，请到官网确认。" : "Some entries or dates couldn't be verified. Check the website."
    }
  }
}

enum OpenReviewParser {
  typealias Object = [String: Any]

  static func field(_ object: Object, _ name: String) -> String {
    let raw = (object[name] as? Object)?["value"] ?? object[name]
    let text = raw as? String ?? (raw as? NSNumber)?.stringValue ?? ""
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func instant(_ raw: Any?) -> Date? {
    guard let ms = (raw as? NSNumber)?.doubleValue ?? (raw as? String).flatMap(Double.init),
          (946684800000...4102444800000).contains(ms) else { return nil }
    return Date(timeIntervalSince1970: floor(ms / 1000))
  }

  private static func compact(_ name: String) -> String {
    name.lowercased().filter { $0.isLetter || $0.isNumber }
  }
  private static func tag(_ invitation: String) -> String {
    compact(invitation.components(separatedBy: "/").last ?? "")
  }

  private static func activity(_ note: Object, profile: String) -> ReviewEntry? {
    guard let id = note["id"] as? String, instant(note["ddate"]) == nil else { return nil }
    let tags = (note["invitations"] as? [String] ?? []).map(tag)
    let content = note["content"] as? Object ?? [:]
    let author = (note["signatures"] as? [String] ?? []).contains {
      $0 == profile || $0.lowercased().hasSuffix("/authors") || $0.contains("/Authors/")
    }
    let decision = field(content, "decision")
    let kind: ReviewActivity
    var detail = ""
    if tags.contains(where: { $0.contains("decision") || $0 == "acceptance" }) {
      kind = .decision
      detail = String(decision.prefix(76))
    } else if tags.contains(where: { ["withdrawal","withdraw","withdrawnsubmission"].contains($0) }) {
      kind = .withdrawn
    } else if tags.contains(where: { $0.contains("metareview") }) {
      kind = .metaReview
    } else if tags.contains(where: { $0.contains("rebuttal") || $0.contains("authorresponse") }) {
      kind = .response
    } else if tags.contains(where: { $0.contains("comment") || $0.contains("discussion") || $0.contains("response") || $0.contains("reply") }) {
      kind = author ? .response : .message
    } else if tags.contains(where: { $0 == "review" || $0.hasSuffix("officialreview") || $0 == "paperreview" || $0 == "reviewerreport" || $0 == "officialpaperreview" }) {
      kind = .review
      for key in ["rating", "overall_assessment", "overall_recommendation", "recommendation", "overall_score", "score"] {
        let rating = field(content, key)
        guard !rating.isEmpty else { continue }
        let value = rating.prefix { $0.isNumber || $0 == "." || $0 == "-" || $0 == "+" }
        detail = String((value.isEmpty ? rating.prefix(24) : value.prefix(8)))
        break
      }
    } else { return nil }
    return ReviewEntry(id: id, kind: kind,
      date: instant(note["mdate"]) ?? instant(note["cdate"]) ?? instant(note["tcdate"]), detail: detail)
  }

  static func paper(_ note: Object, profile: String) -> ReviewPaper? {
    guard let id = note["id"] as? String, !id.isEmpty, (note["forum"] as? String ?? id) == id,
          note["replyto"] as? String == nil, instant(note["ddate"]) == nil,
          let content = note["content"] as? Object, !field(content,"title").isEmpty,
          let invitation = (note["invitations"] as? [String])?.first(where: {
            let name = tag($0)
            return name.contains("submission") || ["paper","abstract","manuscript"].contains(name)
          }) else { return nil }
    let domain = (note["domain"] as? String) ?? invitation.components(separatedBy: "/-/").first ?? ""
    let parts = domain.split(separator: "/").map(String.init)
    let venue = field(content,"venue")
    let year = parts.first { $0.count == 4 && Int($0) != nil }
    let series = parts.first?.components(separatedBy: ".").first ?? "OpenReview"
    let fallback = [series, year].compactMap { $0 }.joined(separator: " ")
    let status = compact(field(content,"status"))
    let reviewing = status == "underreview" || compact(venue).hasPrefix("underreview") || compact(field(content,"venueid")).hasSuffix("underreview")
    let name = venue.isEmpty || compact(venue).hasPrefix("underreview") || ["submitted","submittedto"].contains(compact(venue))
      ? fallback : venue.replacingOccurrences(of: "Submitted to ", with: "")
    var entries = [ReviewEntry(id: id, kind: .submitted, date: instant(note["cdate"]) ?? instant(note["tcdate"]))]
    if reviewing {
      entries.append(.init(id: id + "-reviewing", kind: .underReview, date: instant(note["mdate"])))
    }
    let details = note["details"] as? Object
    let replies = details?["replies"] as? [Object] ?? []
    for reply in replies {
      if let entry = activity(reply, profile: profile), !entries.contains(where: { $0.id == entry.id }) {
        entries.append(entry)
      }
    }
    let venueID = field(content,"venueid").lowercased()
    if venueID.contains("withdrawn") || tag(invitation).contains("withdrawn") {
      if !entries.contains(where: { $0.kind == .withdrawn }) {
        entries.append(.init(id: id + "-withdrawn", kind: .withdrawn, date: instant(note["mdate"])))
      }
    } else if !entries.contains(where: { $0.kind == .decision }) {
      let decision = field(content, "decision")
      let explicit = ["accept", "accepted", "reject", "rejected", "deskreject", "majorrevision", "minorrevision"].contains(status)
      let result = !decision.isEmpty ? decision : (explicit ? field(content,"status") : (venueID.contains("rejected") ? "Reject" : ""))
      if !result.isEmpty {
        entries.append(.init(id: id + "-decision", kind: .decision, date: instant(note["mdate"]), detail: String(result.prefix(76))))
      }
    }
    entries.sort { ($0.date ?? .distantPast, $0.id) < ($1.date ?? .distantPast, $1.id) }
    return ReviewPaper(id: id, venue: String(name.prefix(120)), domain: domain, number: note["number"] as? Int,
                       title: String(field(content,"title").prefix(500)), entries: entries)
  }

  static func applyTasks(_ invitations: [Object], to papers: inout [ReviewPaper], now: Date) {
    for item in invitations {
      guard let invitation = item["id"] as? String, let due = instant(item["duedate"]), due > now,
            instant(item["ddate"]) == nil else { continue }
      let name = tag(invitation)
      let kind: ReviewActivity
      if name.contains("reviewerresponse") || name.contains("reviewrevision") || name.contains("acknowledg") { continue }
      if name.contains("rebuttal") || name.contains("authorresponse") || name.contains("authorfeedback") {
        kind = .rebuttal
      } else if name.contains("cameraready") || name.contains("finalversion") {
        kind = .finalCopy
      } else if name.contains("revision") || name.contains("resubmission") {
        kind = .revision
      } else { continue }
      let details = item["details"] as? Object ?? [:]
      let target = details["replytoNote"] as? Object ?? [:]
      let edit = (item["edit"] as? Object)?["note"] as? Object ?? [:]
      let forum = [target["forum"], target["id"], edit["forum"], edit["replyto"], edit["id"], item["replyForum"]]
        .compactMap { $0 as? String }.first { !$0.isEmpty }
      let match = papers.indices.filter { i in
        let paper = papers[i]
        if let forum { return forum == paper.id }
        guard let n = paper.number, let root = item["domain"] as? String, !root.isEmpty,
              invitation.hasPrefix(root + "/"), paper.domain == root else { return false }
        return invitation.contains("/Submission\(n)/") || invitation.contains("/Paper\(n)/")
      }
      guard match.count == 1, let i = match.first else { continue }
      if ["repliedNotes","repliedEdits"].contains(where: { !(details[$0] as? [Any] ?? []).isEmpty }) { continue }
      if kind == .revision, papers[i].reviews.isEmpty, papers[i].decision == nil,
         !name.contains("resubmission") && !name.contains("major") && !name.contains("minor") { continue }
      let action = ReplyDeadline(kind: kind, date: due, start: instant(item["cdate"]))
      if !papers[i].tasks.contains(where: { $0.key == action.key }) { papers[i].tasks.append(action) }
    }
    for i in papers.indices { papers[i].tasks.sort { $0.date < $1.date } }
  }
}
