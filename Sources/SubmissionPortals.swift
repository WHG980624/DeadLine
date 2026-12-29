import Foundation
import Security

extension ReviewPlatform {
  var portal: URL {
    switch self {
    case .openReview: return URL(string: "https://openreview.net/tasks")!
    case .ieee: return IEEEPortal.dashboard
    case .cmt: return URL(string: "https://cmt3.research.microsoft.com/")!
    case .elsevier: return URL(string: "https://webapps.elsevier.cn/st-wechat/manuscript-query")!
    case .springer: return URL(string: "https://link.springernature.com/home/")!
    case .taylor: return URL(string: "https://rp.tandfonline.com/dashboard/")!
    case .wiley: return URL(string: "https://authors.wiley.com/dashboard")!
    }
  }

  var tabLabel: String {
    switch self {
    case .cmt: return "CMT"
    case .springer: return "Springer"
    case .taylor: return "T&F"
    default: return rawValue
    }
  }

  var symbol: String {
    switch self {
    case .openReview: return "doc.text"
    case .ieee: return "books.vertical"
    case .cmt: return "person.3"
    case .elsevier: return "doc.text.magnifyingglass"
    case .springer: return "book"
    case .taylor: return "text.book.closed"
    case .wiley: return "bookmark"
    }
  }

  var destination: String {
    switch self {
    case .openReview: return "Tasks"
    case .ieee: return "My Manuscripts"
    case .cmt: return "My Conferences"
    case .elsevier: return "Manuscript Number"
    case .springer: return "Your research → Submitted"
    case .taylor: return "Author Dashboard"
    case .wiley: return "My dashboard"
    }
  }

  func instructions(zh: Bool) -> String {
    if self == .elsevier {
      return zh ? "在官网填写稿号和通讯作者英文姓名。\n看到查询结果后，点「同步投稿」。"
                : "Enter the manuscript number and corresponding author’s name on Elsevier. Sync on the results page."
    }
    if self == .cmt {
      return zh ? "登录后打开 My Conferences，\n或在单个会议的 Author Console 同步投稿。"
                : "Sign in, open My Conferences or one Author Console, then click Sync."
    }
    return zh ? "登录后打开 \(destination)，等列表加载完成再点「同步投稿」。"
              : "Sign in, open \(destination) and click Sync when the list is ready."
  }

  func allowsWebsite(_ url: URL?) -> Bool {
    guard let url, url.scheme == "https", let host = url.host?.lowercased(),
          url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
    switch self {
    case .openReview, .cmt: return host == portal.host
    case .ieee: return IEEEPortal.allows(url)
    case .elsevier:
      return host == portal.host && [portal.path, SubmissionPortal.resultPath].contains(url.path)
    case .springer:
      return [portal.host, "my-profile.springernature.com", "idp.springernature.com", "orcid.org"].contains(host)
    case .taylor:
      if [portal.host, "accounts.taylorfrancis.com", "orcid.org"].contains(host) { return true }
      if host == "new-api.taylorfrancis.com" {
        return ["/user-auth/authorize", "/user-auth/callback"].contains(url.path) || url.path.hasPrefix("/user-auth/callback/")
      }
      return host == "api.taylorfrancis.com" && url.path.hasPrefix("/v2/auth/user/auth/")
    case .wiley:
      return [portal.host, "wiley.scienceconnect.io", "orcid.org"].contains(host)
    }
  }

  // Only the author views are eligible. Identity providers and login pages are never parsed.
  func isAuthorPage(_ url: URL?) -> Bool {
    guard let url, allowsWebsite(url) else { return false }
    switch self {
    case .cmt: return !url.path.lowercased().hasPrefix("/user/")
    case .elsevier: return url.path == SubmissionPortal.resultPath
    case .springer:
      return url.host == "my-profile.springernature.com"
        ? ["", "/", "/home", "/research", "/your-research"].contains(url.path)
        : url.host == portal.host && url.path == portal.path
    default: return url.host == portal.host && url.path == portal.path
    }
  }

  func readScript(root: URL? = Bundle.main.resourceURL) throws -> String {
    let name: String
    switch self {
    case .cmt: name = "CMT"
    case .elsevier: name = "Elsevier"
    case .springer: name = "Springer"
    case .taylor, .wiley: name = "Publishers"
    default: throw OpenReviewIssue.malformed
    }
    guard let file = root?.appendingPathComponent("SubmissionReaders/\(name).js"),
          let script = try? String(contentsOf: file, encoding: .utf8) else { throw OpenReviewIssue.malformed }
    return "return (\n" + script + "\n);"
  }
}

struct ReviewProgress: Codable, Equatable {
  let invited: String?
  let accepted: String?
  let completed: String?

  func changed(from old: Self) -> Bool {
    [(invited, old.invited), (accepted, old.accepted), (completed, old.completed)].contains {
      $0.0 != nil && $0.1 != nil && $0.0 != $0.1
    }
  }
}

// The page readers emit a deliberately small set of author-visible fields.
enum SubmissionPortal {
  static let resultPath = "/st-wechat/manuscript-status"

  static func conference(_ slug: String) -> URL? {
    let reserved = ["user","home","help","admin","submission","api","docs","account","conference","conferences"]
    guard slug.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,99}\z"#, options: .regularExpression) != nil,
          !reserved.contains(slug.lowercased()) else { return nil }
    return ReviewPlatform.cmt.portal.appendingPathComponent(slug, isDirectory: true)
  }

  static func resultID(_ url: URL?) -> String? {
    guard let url, ReviewPlatform.elsevier.isAuthorPage(url),
          let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
    let ids = params.filter { $0.name == "id" }
    guard ids.count == 1, let id = ids.first?.value, resultURL(id) != nil else { return nil }
    return id
  }

  static func resultURL(_ id: String) -> URL? {
    guard id.range(of: #"^[a-zA-Z0-9_-]{1,160}\z"#, options: .regularExpression) != nil else { return nil }
    return URL(string: "https://webapps.elsevier.cn" + resultPath + "?id=" + id)
  }

  struct Row: Decodable, Equatable {
    let title, publication, number, status: String
    var submittedAt: TimeInterval?
    var submittedOn, reviewsInvited, reviewsAccepted, reviewsCompleted: String?

    func paper(_ provider: ReviewPlatform, at now: Date) throws -> ReviewPaper {
      let pendingID = number == "pending:" + title
      guard provider.experimental, !title.isEmpty, title.count <= 2000, !publication.isEmpty, publication.count <= 250,
            !status.isEmpty, status.count <= 96, !number.isEmpty, (number.count <= 150 || pendingID),
            ![title, publication, status, number].contains(where: { $0.contains(where: \.isNewline) })
      else { throw OpenReviewIssue.malformed }
      let venue = publication.trimmingCharacters(in: .whitespacesAndNewlines)
      let id = provider.key + ":" + String(venue.utf8.count) + ":" + venue.lowercased() + ":" + number
      var events = [ReviewEntry]()
      var date = submittedOn
      if let submittedAt, submittedAt > 0, submittedAt < 4_102_444_800 {
        date = Shixu.dateText(Date(timeIntervalSince1970: submittedAt), "yyyy-MM-dd", timeZone: TimeZone(secondsFromGMT: 0)!)
      }
      if let date, !date.isEmpty {
        events.append(.init(id: id + "-sent", kind: .submitted, date: nil, detail: String(date.prefix(50))))
      }
      events.append(.init(id: UUID().uuidString, kind: .journalStatus, date: now, detail: status))
      let cmt = provider == .cmt
      let display = cmt ? venue.replacingOccurrences(of: #"(?<=[A-Za-z])(?=20\d\d$)"#, with: " ", options: .regularExpression) : venue
      var item = ReviewPaper(id: id, venue: display, domain: cmt ? venue : (provider.portal.host ?? ""),
                             title: title, entries: events,
                             manuscriptID: pendingID ? nil : number, sourcePlatform: provider)
      if provider == .elsevier && [reviewsInvited, reviewsAccepted, reviewsCompleted].contains(where: { $0 != nil }) {
        item.reviewProgress = ReviewProgress(invited: reviewsInvited, accepted: reviewsAccepted, completed: reviewsCompleted)
      }
      return item
    }
  }

  struct Page: Decodable, Equatable {
    var kind: String?
    var sites: [String]?
    var site: String?
    var partial: Bool?
    var rows: [Row]?
    var paper: Row?
    var verification: Bool?
    var error: String?
  }

  static func parse(_ raw: String, for platform: ReviewPlatform) throws -> Page? {
    guard !raw.isEmpty else { return nil }
    if raw == "rate-limited" { throw OpenReviewIssue.limited }
    if raw == "incomplete" { throw OpenReviewIssue.partial }
    guard raw.utf8.count < 4_000_000 else { throw OpenReviewIssue.malformed }
    let data = Data(raw.utf8)
    if platform == .cmt || platform == .elsevier {
      guard var page = try? JSONDecoder().decode(Page.self, from: data) else { throw OpenReviewIssue.malformed }
      if page.verification == true { throw OpenReviewIssue.verify }
      if let error = page.error { throw error.contains("限流") ? OpenReviewIssue.limited : OpenReviewIssue.authorPage }
      if platform == .elsevier {
        guard let paper = page.paper else { throw OpenReviewIssue.authorPage }
        return Page(rows: [paper])
      }
      switch page.kind {
      case "login": throw OpenReviewIssue.signIn
      case "wait": return nil
      case "empty", "emptyAuthor": page.rows = []
      case "partial": throw OpenReviewIssue.partial
      case "author":
        guard let site = page.site, conference(site) != nil,
              let rows = page.rows, !rows.isEmpty, rows.allSatisfy({ $0.publication == site }) else { throw OpenReviewIssue.malformed }
      case "list":
        guard let sites = page.sites, !sites.isEmpty, sites.allSatisfy({ conference($0) != nil }) else { throw OpenReviewIssue.malformed }
      default: throw OpenReviewIssue.authorPage
      }
      return page
    }
    guard let rows = try? JSONDecoder().decode([Row].self, from: data) else { throw OpenReviewIssue.malformed }
    return Page(rows: rows)
  }
}

// Elsevier result IDs can grant access to a manuscript. Keep them out of the
// JSON files, UI, logs and notifications. Only opaque local routes are keys.
enum ManuscriptLinks {
  private static func query(_ session: UUID) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: "local.shixu.deadlines.elsevier",
     kSecAttrAccount as String: session.uuidString]
  }

  static func load(session: UUID) throws -> [String: String] {
    var request = query(session)
    request[kSecReturnData as String] = true
    var result: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &result)
    if status == errSecItemNotFound { return [:] }
    guard status == errSecSuccess, let data = result as? Data,
          let links = try? JSONDecoder().decode([String: String].self, from: data)
    else { throw OpenReviewIssue.storage }
    return links
  }

  static func save(session: UUID, route: UUID, result: String) throws {
    guard SubmissionPortal.resultURL(result) != nil else { throw OpenReviewIssue.authorPage }
    var links = try load(session: session)
    if links[route.uuidString] == result { return }
    links[route.uuidString] = result
    let attributes = [kSecValueData as String: try JSONEncoder().encode(links)] as [String: Any]
    var item = query(session)
    var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
    if status == errSecItemNotFound {
      item[kSecAttrLabel as String] = "DeadLine · Elsevier"
      item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      item.merge(attributes) { _, new in new }
      status = SecItemAdd(item as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw OpenReviewIssue.storage }
  }

  static func clear(session: UUID) throws {
    let status = SecItemDelete(query(session) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw OpenReviewIssue.storage }
  }
}
