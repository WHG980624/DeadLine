import Foundation
import UserNotifications

// All HTTP fixtures and user identities are synthetic. No account or real notification needed.
@main @MainActor private enum OpenReviewIntegration {
  static func main() async throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent("reviews-\(UUID())")
    defer { try? files.removeItem(at: root) }
    func check(_ value: Bool, _ label: String) throws {
      guard value else { throw AppError.invalid(label) }
      print("PASS \(label)")
    }
    let user = "~Local_Author1"
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let venue = "Test.cc/2027/Conference"
    typealias Object = OpenReviewAPI.Object
    var pageCalls = [String]()
    var notes = [[String: Any]]()
    func fetch(_ path: String, _ fields: [String:String]) async throws -> Object {
      pageCalls.append(path)
      switch path {
      case "refreshToken": return ["profile":user]
      case "notes":
        guard fields["content.authorids"] == user, fields["details"] == "replies", let offset = Int(fields["offset"] ?? ""),
              let max = Int(fields["limit"] ?? "") else { throw AppError.invalid("query") }
        return ["notes":Array(notes.dropFirst(offset).prefix(max)), "count":notes.count]
      case "invitations":
        guard fields["invitee"] == "true", fields["duedate"] == "true", fields["type"] == "note" else { throw AppError.invalid("author tasks") }
        return ["invitations":[]]
      default: throw AppError.invalid("unexpected endpoint")
      }
    }
    for i in 1...22 {
      let note: Object = ["id":"t\(i)", "forum":"t\(i)", "number":i, "domain":venue, "invitations":[venue+"/-/Submission"],
        "content":["title":["value":"Private \(i)"]], "details":["replies":[]]]
      notes.append(note)
    }
    var m = ReviewMonitor(root: root)
    func pull(_ force: Bool = true, at: Date = now) async -> Bool {
      await m.refresh(force: force, now: at) { try await OpenReviewAPI.load(expected:m.board.account,now:at,request:fetch) }
    }
    try check(!SubmissionBrowser.trusted(URL(string:"http://openreview.net")) &&
              !SubmissionBrowser.trusted(URL(string:"https://openreview.net.example.org")) &&
              !SubmissionBrowser.trusted(URL(string:"https://user@openreview.net/login")) &&
              SubmissionBrowser.trusted(URL(string:"https://openreview.net/login")), "restrict sign-in to the official HTTPS origin")
    try check(!(await pull(false)) && pageCalls.isEmpty, "no network before sign-in")
    try check(await pull() && m.board.papers.count == 22 && m.board.pending.isEmpty, "first author import is silent")
    try check(pageCalls == ["refreshToken","notes","notes","invitations"], "pagination and author tasks")
    let mode = try files.attributesOfItem(atPath:m.file.path)[.posixPermissions] as? Int
    try check(mode == 0o600, "private file mode")
    try check(!(await pull(false,at:now.addingTimeInterval(3600))) && pageCalls.count == 4, "an hour no longer triggers a check")
    m = ReviewMonitor(root:root)
    try check(!(await pull(false,at:now.addingTimeInterval(86399))) && pageCalls.count == 4, "daily interval survives restart")
    let route = m.board.papers[0].route
    let reply: Object = ["id":"r","invitations":[venue+"/Submission1/-/Official_Review"],
                         "content":["rating":["value":5]]]
    notes[0]["details"] = ["replies":[reply]]
    try check(await pull(false,at:now.addingTimeInterval(86400)) && m.board.pending.count == 1, "new review queued after 24 hours")
    try check(!(await pull(false,at:now.addingTimeInterval(86500))) && pageCalls.count == 8, "wake after refresh cannot duplicate it")
    var sent = [UNNotificationRequest]()
    func flush(_ awake: Bool, _ date: Date = now) async throws {
      try await m.deliver(awake:{awake},lang:.zhHans,zone:Shixu.beijing,now:date) {
        sent.append(ReminderNotifications.request(for:$0))
      }
    }
    try await flush(false)
    try check(sent.isEmpty && !m.board.pending.isEmpty, "no posting on locked screen")
    m = ReviewMonitor(root:root)
    do {
      try await m.deliver(awake:{true},lang:.zhHans,zone:Shixu.beijing,now:now) { _ in throw OpenReviewIssue.network }
      throw AppError.invalid("expected delivery failure")
    } catch OpenReviewIssue.network {}
    try await flush(true)
    try await flush(true)
    try check(sent.count == 1 && sent[0].content.userInfo["submission"] as? String == route.uuidString &&
        sent[0].content.userInfo["section"] as? Int == ReviewBoard.section && !sent[0].content.body.contains("Private"),
        "failed delivery retried once after restart, opaque route retained")
    try check(m.board.papers.first?.unread == .review, "delivered banner does not clear unread mark")
    m.markRead(route)
    let reopened = ReviewMonitor(root:root)
    try check(reopened.board.papers.first?.unread == nil, "read state persists separately from notification ledger")
    let due = ReplyDeadline(kind:.revision,date:now.addingTimeInterval(7*86400),start:now)
    try check(m.edit(route) { $0.manual = due }, "custom deadline saved")
    try await flush(true)
    try await flush(true, now.addingTimeInterval(6*86400))
    try await flush(true, now.addingTimeInterval(7*86400-1800))
    try await flush(true, now.addingTimeInterval(7*86400-900))
    try check(sent.count == 4, "7d / 24h / 1h windows, once each")
    m = ReviewMonitor(root:root)
    try await flush(true, now.addingTimeInterval(7*86400-1200))
    try check(sent.count == 4 && m.board.papers.first?.manual == due, "manual deadline and sent ledger persist")
    let oldData = try Data(contentsOf:m.file)
    _ = await m.refresh(force:true, now:now) {throw OpenReviewIssue.network}
    try check(try Data(contentsOf:m.file) == oldData, "network failure preserves snapshot")
    _ = await m.refresh(force:true, now:now) {try await OpenReviewAPI.load(expected:"~Other1",now:now,request:fetch)}
    try check(m.issue == .differentAccount && m.board.account == user && pageCalls.last == "refreshToken", "foreign account aborts before reading notes")
    try await flush(true)
    try await flush(true)
    try check(sent.count == 5 && m.board.reauthenticate, "sign-in prompt delivered once")
    try check(await pull() && !m.board.reauthenticate, "reauthorization restores tracking")
    let failedAt = now.addingTimeInterval(3*86400)
    _ = await m.refresh(now:failedAt) { throw OpenReviewIssue.network }
    m = ReviewMonitor(root:root)
    let lastCalls = pageCalls.count
    try check(!(await pull(false,at:failedAt.addingTimeInterval(3600))) && pageCalls.count == lastCalls &&
              m.board.lastSync == now, "failed background checks retain history without hourly retries")
    try check(await pull(at:failedAt.addingTimeInterval(3601)) && m.board.lastAutomaticFailure == nil,
              "manual refresh works immediately and resets the daily clock")
    _ = await m.refresh(force:true,now:failedAt.addingTimeInterval(3700)) {
      ReviewSnapshot(profile: user, papers: m.board.papers, tasksVerified: false)
    }
    try check(ReviewMonitor(root:root).issue == .partial, "unfinished task verification survives relaunch")
    try Data("corrupt".utf8).write(to:m.file)
    let blocked = ReviewMonitor(root:root)
    let attempted = await blocked.refresh(force:true,now:now) {throw OpenReviewIssue.network}
    let retained = try Data(contentsOf:m.file)
    try check(blocked.blocked && !attempted && retained == Data("corrupt".utf8), "damaged cache never overwritten")
  }
}
