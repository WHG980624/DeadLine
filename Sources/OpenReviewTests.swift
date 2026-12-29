import Foundation

enum OpenReviewTests {
  static func run(_ check: (Bool, String) throws -> Void) throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let account = "~Test_Author1"
    let domain = "ICLR.cc/2027/Conference"
    let prefix = domain + "/Submission42/-/"
    typealias Object = OpenReviewParser.Object
    let review: Object = ["id":"r","invitations":[prefix + "Official_Review"],
      "content":["rating":["value":"8: Strong accept"],"review":["value":"not-for-cache"]],"cdate":1_799_999_000_000]
    let response: Object = ["id":"a","invitations":[prefix + "Official_Comment"],
      "signatures":[domain + "/Submission42/Authors"],"mdate":1_799_999_100_000]
    let comment: Object = ["id":"c","invitations":[prefix + "Official_Comment"],
      "signatures":[domain + "/Submission42/Reviewer_1"],"mdate":1_799_999_200_000]
    let decision: Object = ["id":"d","invitations":[prefix + "Decision"],
      "content":["decision":["value":"Accept (Poster)"]],"mdate":1_799_999_900_000]
    func paper(_ replies: [Object]) throws -> ReviewPaper {
      let note: Object = ["id":"forumA","forum":"forumA","number":42,"invitations":[domain + "/-/Submission"],
         "content":["title":["value":"Private title"],"venue":["value":"Submitted to ICLR 2027"]],
         "cdate":1_795_000_000_000, "details":["replies":replies]]
      guard let p = OpenReviewParser.paper(note, profile: account) else { throw AppError.invalid("Invalid submission") }
      return p
    }
    var p = try paper([response,review])
    try check(p.reviews.map(\.detail) == ["8"] && p.venue == "ICLR 2027" && p.number == 42, "OpenReview 解析会议、稿号和评分")
    try check(p.entries.map(\.kind) == [.submitted,.review,.response], "OpenReview 按时间排列并识别本人回复")
    let same = try paper([review,response])
    try check(p.change(since:same,now:now) == nil, "回复顺序变化不重复通知")
    let original = try paper([])
    var reviewing = original
    reviewing.entries.append(.init(id: "stage", kind: .underReview, date: now))
    try check(reviewing.status(at: now,lang:.zhHans) == "审稿中" && original.status(at: now, lang:.zhHans) == "已投稿",
              "只有官网明确提供审稿状态才标记审稿中")
    let own = try paper([response])
    try check(own.change(since:original,now:now) == nil, "只发出作者回复不误报新消息")
    try check(p.change(since:original,now:now) == .review, "新评审触发一次更新")
    let next = try paper([response,review,comment])
    try check(next.change(since:p,now:now) == .message, "收到讨论回复触发提醒")
    let result = try paper([decision,comment,review,response])
    try check(result.change(since:next,now:now) == .decision && result.decision?.detail == "Accept (Poster)", "识别录用与最终决定")
    var task: Object = ["id":prefix+"Rebuttal","duedate":1_800_018_000_000,"expdate":1_800_036_000_000,
                        "details":["replytoNote":["forum":"forumA","id":"r"]]]
    var papers = [p]
    var wrong = task
    wrong["details"] = ["replytoNote":["forum":"unrelated"]]
    var reviewer = task
    reviewer["id"] = prefix+"Official_Review"
    var graceOnly = task
    graceOnly["duedate"] = nil
    var answered = task
    answered["details"] = ["replytoNote":["forum":"forumA"], "repliedNotes":[["id":"x"]]]
    OpenReviewParser.applyTasks([wrong,reviewer,graceOnly,answered],to:&papers,now:now)
    try check(papers[0].tasks.isEmpty, "忽略其他投稿、审稿人任务、宽限期和已回复任务")
    OpenReviewParser.applyTasks([task,task],to:&papers,now:now)
    p = papers[0]
    try check(p.tasks.count == 1 && p.deadline(at:now)?.date == now.addingTimeInterval(18000), "只按作者任务的正式截止时间提醒并合并相同期限")
    task["id"] = prefix+"Revision"
    task["domain"] = domain
    task["details"] = nil
    OpenReviewParser.applyTasks([task],to:&papers,now:now)
    try check(papers[0].tasks.contains { $0.kind == .revision }, "同一会议和稿号下识别返修任务")
    var board = ReviewBoard()
    func apply(_ value: ReviewPaper) throws { try board.apply(.init(profile: account, papers:[value]),now:now) }
    func events(_ offset: Double = 0) -> [ReminderEvent] { board.events(now:now.addingTimeInterval(offset),lang:.zhHans,zone:Shixu.beijing) }
    try apply(original)
    try check(events().isEmpty, "首次连接不推送历史评审")
    try apply(p)
    try check(board.papers.first?.unread == .review, "新评审在投稿进度中保留未读标记")
    let alerts = events()
    try check(alerts.count == 1 && alerts[0].body.contains("截止") && !alerts[0].body.contains(p.title)
              && alerts[0].section == ReviewBoard.section && alerts[0].reviewRoute == original.route,
              "通知只包含更新类型和期限，点击定位投稿")
    board.record(alerts[0])
    try check(events().isEmpty && events(15000).count == 1 && events(19000).isEmpty, "变更与同阶段提醒合并，临期再提醒，过期不补发")
    let manual = ReplyDeadline(kind: .revision, date: now.addingTimeInterval(14*86400), start: now)
    board.papers[0].manual = manual
    try apply(next)
    try check(board.papers[0].deadline(at:now) == manual && manual.allottedDays(in: Shixu.beijing) == 14, "保留邮件手动期限及返修天数")
    let raw = try JSONCodec.encoder.encode(board)
    let saved = try JSONCodec.decoder.decode(ReviewBoard.self,from:raw)
    try check(saved.papers == board.papers && !String(decoding:raw,as:UTF8.self).contains("not-for-cache"),
              "本机只保存必要投稿信息，无评审原文")
    try board.apply(.init(profile:account,papers:[]),now:now)
    try check(board.papers.count == 1 && !board.papers[0].current && board.papers[0].decision == nil,
              "官网暂未返回稿件时保留并标记，不臆测结果")
    do {
      try board.apply(.init(profile:"~Another1",papers:[]),now:now)
      throw AppError.invalid("Unexpected account change")
    } catch OpenReviewIssue.differentAccount {}
    try check(board.account == account && board.papers.count == 1, "不同账号不会覆盖原稿件")
    board.needsLogin(now:now)
    let auth = events()
    try check(auth.count == 1 && auth[0].title == "OpenReview", "会话过期可提醒重新登录")
    board.record(auth[0])
    board.needsLogin(now:now)
    try check(events().isEmpty, "登录失效提醒去重")
    board.alerts = false
    try apply(result)
    try check(events().isEmpty, "关闭投稿提醒后静默同步")
    var journal = ReviewBoard()
    let portal = "ieee:" + journal.session.uuidString
    var card = IEEEPortal.Card(code: "TIP-2026-1001", title: "Test", journal: "IEEE TIP", status: "Under Review")
    func receive() throws {
      let papers = try IEEEPortal.papers([card], at: now)
      try journal.apply(ReviewSnapshot(profile: portal, papers: papers), now: now)
    }
    try receive()
    try receive()
    try check(journal.papers.count == 1 && journal.papers[0].entries.count == 1 && journal.pending.isEmpty,
              "IEEE 初次导入与重复状态不打扰")
    card.status = "Major Revision"
    card.due = "12 March 2027"
    try receive()
    let updates = journal.events(now: now, lang: .zhHans, zone: Shixu.beijing)
    try check(updates.count == 1 && updates[0].reviewPlatform == .ieee && updates[0].title.contains("大修"),
              "IEEE 大修通知定位到期刊稿件")
    try check(journal.papers[0].dueNotice == card.due && journal.papers[0].tasks.isEmpty,
              "IEEE 不将仅有日期的期限补成虚构时刻")
    journal.record(updates[0])
    card.status = "Under Review"
    card.code += ".R1"
    card.due = nil
    try receive()
    try check(journal.papers.count == 1 && journal.papers[0].entries.count == 3 &&
              journal.papers[0].status(at: now, lang: .zhHans) == "审稿中", "IEEE 返修稿沿用原审稿历史")
    try check(!journal.dueForCheck(at: now.addingTimeInterval(86399)) &&
              journal.dueForCheck(at: now.addingTimeInterval(86400)), "每日检查从上次同步满 24 小时开始")
    try check(Set(ReviewPlatform.allCases.map(\.filename)).count == 7, "七个投稿平台的本地记录分开保存")
    let cmt = SubmissionPortal.Row(title: "Test", publication: "Demo2027", number: "11", status: "Accepted (Poster)")
    let conference = try cmt.paper(.cmt, at: now)
    try check(conference.decision != nil && conference.platform == .cmt && conference.venue == "Demo 2027",
              "CMT 录用状态和会议名称")
    if Bundle.main.bundleURL.pathExtension == "app" {
      for platform in ReviewPlatform.allCases where platform.experimental {
        let script = try platform.readScript()
        try check(script.contains("window.top"), "\(platform.rawValue) 读取脚本已随应用打包")
      }
      let notices = ["ccfddl-MIT", "paperdeck-MIT"].allSatisfy {
        Bundle.main.url(forResource: $0, withExtension: "txt", subdirectory: "licenses") != nil
      }
      try check(notices, "第三方许可已随应用打包")
    }
  }
}
