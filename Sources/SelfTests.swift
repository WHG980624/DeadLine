import Foundation
import ImageIO

enum SelfTests {
  @MainActor static func run() throws {
    func date(_ raw:String)->Date {Shixu.parseDate(raw)!}
    func check(_ condition:Bool,_ message:String) throws {if !condition {throw AppError.invalid(message)};print("PASS \(message)")}
    var s=Subscription();s.name="Cycle test";s.timeZone="Asia/Shanghai";s.nextRenewal=date("2027-01-31T14:35:00+08:00")
    let feb=try s.recordingRenewal(true),mar=try feb.recordingRenewal(true)
    try check(Shixu.dateText(feb.nextRenewal,"yyyy-MM-dd HH:mm")=="2027-02-28 14:35" && Shixu.dateText(mar.nextRenewal,"yyyy-MM-dd HH:mm")=="2027-03-31 14:35","月末续费保留 31 日锚点与精确时分")
    s.cycle = .yearly;s.nextRenewal=date("2028-02-29T09:15:00+08:00")
    let nextYear=try s.advanced();try check(Shixu.dateText(nextYear.nextRenewal,"yyyy-MM-dd HH:mm")=="2029-02-28 09:15","闰年续费保留精确时分")
    s.cycle = .monthly;s.nextRenewal=date("2026-12-11T00:08:00+08:00")
    let reminder24h=try s.reminderDate();let reminder1h=try s.reminderDate(leadMinutes:60)
    try check(reminder24h==date("2026-12-10T00:08:00+08:00") && reminder1h==date("2026-12-10T23:08:00+08:00"),"订阅按精确到期时刻提前 24 小时与 1 小时计算提醒")
    try check(!s.needsRenewalDecision(at:date("2026-12-11T00:07:00+08:00")) && s.needsRenewalDecision(at:date("2026-12-11T00:08:00+08:00")),"续费确认条在精确到期时刻出现")
    let expired=try s.recordingRenewal(false);try check(expired.status=="expired" && expired.nextRenewal==s.nextRenewal && expired.id==s.id,"未续费保留记录与到期时间")
    s.cycle = .quarterly
    let quarterly=try s.advanced();try check(Shixu.dateText(quarterly.nextRenewal,"yyyy-MM-dd HH:mm")=="2027-03-11 00:08","季度续费保留精确时分")
    s.cycle = .custom;s.customDays=17
    let custom=try s.advanced();try check(Shixu.dateText(custom.nextRenewal,"yyyy-MM-dd HH:mm")=="2026-12-28 00:08","自定义周期保留精确时分")
    let c=Shixu.Conference(id:"test",name:"TEST",year:2027,field:"vision",meeting:"",source:"https://example.com",note:"",milestones:[.init(id:"test-paper",title:"全文",due:"2026-12-11T23:59:00-12:00",original:"AoE")])
    var d=ReminderData(catalog:.init(version:1,verifiedOn:"2026-11-23",rankingSource:"",conferences:[c]),subscriptions:[s])
    d.language = .zhHans
    d.timeZonePreference = .beijing
    let now=date("2026-12-10T00:10:00+08:00")
    let events=ReminderPlanner.ready(d,now:now,awake:true)
    try check(events.count==2 && events.contains { $0.title.contains("还有 3 天截稿") },"全文和订阅分别检查最相关的提醒")
    try check(events.first(where: { $0.section == 0 })?.deadline==date("2026-12-12T19:59:00+08:00"),"AoE 截止时区不偏移")
    d.muted=["test"];try check(ReminderPlanner.ready(d,now:now,awake:true).map(\.section)==[1],"会议静音不影响订阅")
    d.subscriptions=[expired];try check(ReminderPlanner.ready(d,now:now,awake:true).isEmpty,"已过期订阅不再重复提醒")
    d.subscriptions=[s];try check(ReminderPlanner.ready(d,now:date("2026-12-12T00:00:00+08:00"),awake:true).isEmpty,"未经续费确认不创建未来账期提醒")
    let roundtrip=try JSONCodec.decoder.decode(ReminderData.self,from:JSONCodec.encoder.encode(d));try roundtrip.validate()
    try check(roundtrip.subscriptions==d.subscriptions && roundtrip.muted==d.muted,"数据存储往返一致")
    try testFirstLaunch(check, conference: c, subscription: s)
    try testCCFDDL(check)
    try testDirectoryAndCustomConferences(check)
    try testAwakeReminders(check)
    try testV110Features(check)
    try OpenReviewTests.run(check)
    let icons: [(QuotaFeed, String)] = [(.codex, "ChatGPT"), (.agyStatus, "Antigravity"), (.claude, "Claude")]
    for (feed, name) in icons {
      guard let file = feed.iconURL(), file.lastPathComponent == name + ".png",
            let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw AppError.invalid("缺少或损坏的平台图标 \(name)")
      }
      try check(image.width == 512 && image.height == 512, "\(feed.name) 内置图标 \(name) 512 × 512")
    }
    try QuotaFeedTests.run(check)
    try testQuotaReminders(check)
  }

  @MainActor private static func testFirstLaunch(_ check: (Bool, String) throws -> Void,
                                                conference: Shixu.Conference, subscription: Subscription) throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DeadLine-\(UUID())")
    defer { try? FileManager.default.removeItem(at: dir) }
    let clean = ReminderStore(root: dir)
    try check(!clean.blocked && clean.data.catalog.conferences.isEmpty && clean.data.subscriptions.isEmpty,
              "首次启动没有预置会议或订阅")
    try check(clean.data.selectedQuotaFeeds.isEmpty && clean.data.naturalResetDates == nil && clean.quotaCache.isEmpty,
              "首次启动不关注任何额度平台，也没有个人提醒")
    try check(Bundle.main.url(forResource: "conferences", withExtension: "json") == nil,
              "应用包不包含示例会议")
    try check(clean.submissionBar.order.isEmpty && clean.reviewMonitors.isEmpty &&
              ReviewPlatform.allCases.allSatisfy { clean.monitor(for: $0).board.account == nil && clean.monitor(for: $0).board.papers.isEmpty },
              "投稿平台、登录和稿件均为空")
    var old = clean.data
    old.quotaFeedIDs = nil
    old.catalog.conferences = [conference]
    old.subscriptions = [subscription]
    let due = Date(timeIntervalSince1970: 2_000_000_000)
    old.naturalResetDates = [QuotaFeed.claude.rawValue: due]
    try JSONCodec.encoder.encode(old).write(to: clean.file, options: .atomic)
    let migrated = ReminderStore(root: dir)
    try check(!migrated.blocked && migrated.data.subscriptions == [subscription] &&
              migrated.data.catalog.conferences == [conference] && migrated.data.selectedQuotaFeeds == [.claude] &&
              migrated.data.naturalResetDates?[QuotaFeed.claude.rawValue] == due,
              "升级保留会议、订阅和个人重置提醒，不会自动关注其他平台")
    var removed = migrated.data
    removed.selectQuotaFeeds([])
    let restored = try ReminderStore.decodeAndValidateBackup(from: JSONCodec.encoder.encode(removed))
    try check(restored.selectedQuotaFeeds.isEmpty && restored.naturalResetDates == nil,
              "全部移除后恢复备份仍为空，不会重新启用提醒")
  }

  private static func testQuotaReminders(_ check: (Bool, String) throws -> Void) throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var post = QuotaSignal(id: "one", kind: .scheduled, scope: .automatic, publishedAt: now, exactAt: now.addingTimeInterval(3600))
    func events(_ list: [QuotaSignal], _ at: Date, _ ledger: ReminderLedger? = nil,
                awake: Bool = true, fresh: Bool = true, current: Bool = true) -> [ReminderEvent] {
      let snapshot = QuotaSnapshot(checkedAt: at, signals: list, isCurrent: current)
      return QuotaTracking.reminders(cache: [QuotaFeed.codex.rawValue: snapshot], fresh: fresh ? [.codex] : [], ledger: ledger, now: at,
                                     lang: .zhHans, zone: TimeZone(secondsFromGMT: 0)!, awake: awake)
    }
    var ledger = ReminderLedger()
    let announced = events([post], now)
    try check(announced.count == 1 && announced.first?.section == 4 && announced.first?.title.contains("已公布") == true, "临时自动重置：公布时通知，点击直达额度页")
    guard let first = announced.first else { return }
    ledger.record(first, now: now)
    try check(events([post], now, ledger).isEmpty, "刷新与重新读取同一公告不重复弹窗")
    let soon = now.addingTimeInterval(31 * 60)
    let near = events([post], soon, ledger)
    try check(near.count == 1 && near.first?.title.contains("29 分钟") == true, "精确时刻进入最后 30 分钟才通知，显示真实剩余分钟数")
    if let event = near.first { ledger.record(event, now: soon) }
    try check(events([post], soon, ledger).isEmpty && events([post], now.addingTimeInterval(3600)).isEmpty, "不会补发重复或已过期的临近提醒")
    post.exactAt = now.addingTimeInterval(7200)
    try check(events([post], now, ledger).count == 1, "同一预告改期会按新的时刻提醒")
    let day = QuotaSignal(id: "day", kind: .scheduled, scope: .automatic, publishedAt: now, startsAt: now, endsAt: now.addingTimeInterval(3600))
    let range = events([day], now)
    var rangeLedger = ReminderLedger()
    if let event = range.first { rangeLedger.record(event, now: now) }
    try check(range.first?.body.contains("大概在") == true && events([day], soon, rangeLedger).isEmpty, "时间窗口只报一次，不把上限当成精确时刻")
    let approxDay = QuotaSignal(id: "approx-day", kind: .scheduled, scope: .automatic, publishedAt: now, estimatedAt: now.addingTimeInterval(3600), dateOnly: true)
    let approxEvents = events([approxDay], now)
    var approxLedger = ReminderLedger()
    if let event = approxEvents.first { approxLedger.record(event, now: now) }
    try check(approxEvents.first?.body.contains("大概是") == true && events([approxDay], soon, approxLedger).isEmpty, "仅到日期的大致排期只报一次，不触发 30 分钟倒计时")
    let done = QuotaSignal(id: post.id, kind: .completed, scope: .automatic, publishedAt: now)
    let credits = QuotaSignal(id: "credit", kind: .scheduled, scope: .credit, publishedAt: now)
    let forecast = QuotaSignal(id: "guess", kind: .forecast, scope: .automatic, publishedAt: now)
    try check(events([done, post, credits, forecast], now).isEmpty, "已兑现、社区预测和重置券均不误发赶用提醒")
    try check(events([post], now, awake: false).isEmpty && events([post], now, fresh: false).isEmpty && events([post], now, current: false).isEmpty, "休眠、未重新核实或上游停滞时不推送旧排期")
  }

  private static func testCCFDDL(_ check: (Bool, String) throws -> Void) throws {
    func date(_ text: String) -> Date { Shixu.parseDate(text)! }
    func tracked(_ name: String, _ year: Int, _ milestones: [Shixu.Milestone] = []) -> Shixu.Conference {
      .init(id: "\(name)-\(year)", name: name, year: year, field: "计算机视觉", meeting: "", source: "https://example.com/",
            note: "保留本地备注", milestones: milestones)
    }
    let now = date("2026-12-01T00:00:00Z")
    var icml = tracked("ICML", 2027, [
      .init(id: "paper", title: "全文截稿", due: "2026-12-10T23:59:59-12:00", original: "AoE"),
      .init(id: "extra", title: "补充材料", due: "2026-12-20T00:00:00Z", original: "UTC")
    ])
    icml.submissionStages = [
      .init(id: "abstract", label: "摘要", note: "待公布"),
      .init(id: "paper", label: "全文截稿", milestoneID: "paper", note: ""),
      .init(id: "supplement", label: "补充材料", milestoneID: "extra", note: "")
    ]
    let acl = tracked("ACL", 2027)
    let pending = tracked("ICCV", 2027)
    let catalog = Shixu.Catalog(version: 1, verifiedOn: "2026-11-16", rankingSource: "",
      conferences: [icml, tracked("IJCAI", 2027), tracked("ECCV", 2026), acl, pending])
    let json = """
      {"conferences":[
        {"title":"icml","confs":[{"year":2027,"timezone":"AoE","timeline":[
          {"abstract_deadline":"2026-12-11 23:59:59","deadline":"2026-12-13 23:59:59","decision_deadline":"2027-04-01 12:00:00"}]}]},
        {"title":"IJCAI","confs":[{"year":2027,"timezone":"UTC+5:30","timeline":[{"deadline":"2027-01-10 23:00:00"}]}]},
        {"title":"ECCV","confs":[{"year":2028,"timezone":"PT","link":"https://example.com/eccv2028","timeline":[{"deadline":"2028-07-01 14:00:00"}]}]},
        {"title":"ICCV","confs":[{"year":2027,"timezone":"AoE","timeline":[{"deadline":"TBD"}]}]},
        {"title":"ACL","confs":[{"year":2028,"timezone":"AoE","timeline":[{"deadline":"2027-01-01 00:00:00"}]},
          {"year":2027,"timezone":"AoE","timeline":[{"deadline":"2027-01-01 00:00:00"}]}]},
        {"title":"SIGIR","confs":[{"year":2027,"timezone":"AoE","timeline":[{"deadline":"2027-01-01 00:00:00"}]}]}
      ]}
      """
    let feed = try JSONDecoder().decode(CCFDDL.Feed.self, from: Data(json.utf8))
    let merged = try CCFDDL.merge(feed, into: catalog, now: now)
    let updated = merged.conferences.first { $0.id == icml.id }!
    try check(updated.milestones.first { $0.id == "paper" }?.date == date("2026-12-14T11:59:59Z"),
              "使用 CCFDDL 的 AoE 延期并保留全文节点 ID")
    let abstract = Shixu.stagesForConference(updated).first { $0.id == "abstract" }
    try check(abstract?.note == "" && updated.milestones.first { $0.id == abstract?.milestoneID }?.date == date("2026-12-12T11:59:59Z"),
              "补上 CCFDDL 已公布的摘要，清除待公布状态")
    try check(updated.milestones.count == 3 && updated.milestones.contains(icml.milestones[1]) && updated.note == icml.note,
              "保留本地补充材料与备注，不导入录用通知")
    let included = merged.conferences.first { $0.name == "ECCV" && $0.year == 2028 }
    try check(included?.milestones.first?.date == date("2028-07-01T21:00:00Z") &&
              merged.conferences.first { $0.name == "IJCAI" }?.milestones.first?.date == date("2027-01-10T17:30:00Z"),
              "同步 ECCV、IJCAI；PT 按夏令时转换，支持半小时偏移")
    try check(merged.conferences.first { $0.id == acl.id }?.milestones.first?.date == date("2027-01-01T12:00:00Z") &&
              !merged.conferences.contains { $0.name == "SIGIR" } && merged.conferences.contains(pending),
              "同步已关注的 ACL 并排除未关注会议，TBD 不抹掉现有记录")
    try check(try CCFDDL.merge(feed, into: merged, now: now).conferences == merged.conferences,
              "重复同步不会新增重复会议或节点")
    let before = ReminderData(catalog: catalog, subscriptions: [])
    let after = ReminderData(catalog: merged, subscriptions: [])
    let oldEvent = ReminderPlanner.ready(before, now: now, awake: true).first { $0.id.hasPrefix("shixu-awake-deadline.paper.") }
    let newEvent = ReminderPlanner.ready(after, now: now, awake: true).first { $0.id.hasPrefix("shixu-awake-deadline.paper.") }
    try check(oldEvent?.deadline == date("2026-12-11T11:59:59Z") && newEvent?.deadline == date("2026-12-14T11:59:59Z") &&
              oldEvent?.id != newEvent?.id, "来源延期后按新截稿时间计算提醒")
    try check(ReminderPlanner.firstPublication(catalog, merged, now: now) == ["IJCAI-2027", "ccfddl-eccv-2028", "ACL-2027", "ccfddl-acl-2028"] &&
              ReminderPlanner.firstPublication(merged, merged, now: now).isEmpty,
              "只标记待公布变有具体日期或新一届，不重复宣布延期或重复同步")

    let last = updated.milestones.last(where: { $0.id == "extra" })!.date!
    let expires = last.addingTimeInterval(30 * 86400)
    func entry(at time: Date) -> Shixu.ConferenceTiming? {
      Shixu.conferenceTimeline(merged, now: time).first { $0.id == icml.id }
    }
    try check(entry(at: last.addingTimeInterval(-1))?.group == .upcoming &&
              entry(at: expires.addingTimeInterval(-1))?.group == .past && entry(at: expires) == nil &&
              merged.conferences.contains(updated), "按最后投稿节点满 30 天隐藏，原记录仍保留")
    try check(Shixu.conferenceTimeline(merged, now: expires).first { $0.id == pending.id }?.group == .pending,
              "没有日期的会议继续待公布")
    let oldState = try JSONCodec.encoder.encode(before)
    let decoded = try JSONCodec.decoder.decode(ReminderData.self, from: oldState)
    try check(decoded.ccfddlLastSync == nil && decoded.catalog.conferences == before.catalog.conferences,
              "未同步的旧格式可直接读取")

    var noteDraft = icml
    noteDraft.note = "改备注，不改截稿"
    let edited = try updated.applyingEdits(noteDraft, from: icml)
    try check(edited.note == noteDraft.note && edited.milestones == updated.milestones &&
              edited.submissionStages == updated.submissionStages, "改备注保留同步后的日期与新节点")
    var dateDraft = icml
    dateDraft.milestones[0].due = "2026-12-15T12:00:00Z"
    try check((try? updated.applyingEdits(dateDraft, from: icml)) == nil,
              "同步与手动修改截止阶段冲突时不覆盖较新的资料")

    var eccv = tracked("ECCV", 2028, [
      .init(id: "local-paper", title: "全文截稿", due: "2028-07-01T12:00:00Z", original: "UTC")
    ])
    eccv.submissionStages = [.init(id: "paper", label: "全文", note: "待公布")]
    var edgeCatalog = catalog
    edgeCatalog.conferences = [pending, eccv]
    let edgeFeed = try JSONDecoder().decode(CCFDDL.Feed.self, from: Data("""
      {"conferences":[
        {"title":"ICCV","confs":[{"year":2027,"timezone":"AoE","timeline":[
          {"abstract_deadline":"2027-03-01 23:59:59","deadline":"TBD"}]}]},
        {"title":"ECCV","confs":[{"year":2028,"timezone":"UTC","timeline":[{"deadline":"2028-07-08 12:00:00"}]}]}
      ]}
      """.utf8))
    let edge = try CCFDDL.merge(edgeFeed, into: edgeCatalog, now: now)
    let abstractDate = date("2027-03-02T11:59:59Z")
    func iccvGroup(at time: Date) -> Shixu.TimingGroup? {
      Shixu.conferenceTimeline(edge, now: time).first { $0.id == pending.id }?.group
    }
    try check(iccvGroup(at: abstractDate.addingTimeInterval(-1)) == .upcoming &&
              iccvGroup(at: abstractDate.addingTimeInterval(1)) == .pending &&
              iccvGroup(at: abstractDate.addingTimeInterval(31 * 86400)) == .pending,
              "仅摘要已截止、全文待公布时不隐藏")
    for title in ["全文截稿", "Full paper", "Full-paper deadline"] {
      eccv.milestones[0].title = title
      edgeCatalog.conferences = [pending, eccv]
      let synced = try CCFDDL.merge(edgeFeed, into: edgeCatalog, now: now)
      let updatedECCV = synced.conferences.first { $0.id == eccv.id }!
      let eccvData = ReminderData(catalog: synced, subscriptions: [])
      let cutoffNotices = ReminderPlanner.ready(eccvData, now: date("2028-07-07T12:00:00Z"), awake: true)
      try check(updatedECCV.milestones.map(\.id) == ["local-paper"] &&
                updatedECCV.milestones.first?.title == title &&
                updatedECCV.submissionStages?.first?.milestoneID == "local-paper" &&
                cutoffNotices.count == 1 &&
                cutoffNotices.first?.id.hasPrefix("shixu-awake-deadline.local-paper.1.") == true &&
                cutoffNotices.first?.deadline == date("2028-07-08T12:00:00Z"),
                "\(title) 关联到原有全文节点，只保留一组提醒")
    }
  }

  private static func testDirectoryAndCustomConferences(_ check: (Bool, String) throws -> Void) throws {
    func date(_ text: String) -> Date { Shixu.parseDate(text)! }
    let now = date("2026-12-01T00:00:00Z")

    // Optional URL and editable field
    let noURL = Shixu.Conference(id: "custom-1", name: "MyWorkshop", year: 2027, field: "软件工程", meeting: "", source: "", note: "", milestones: [])
    let validCatalog = Shixu.Catalog(version: 1, verifiedOn: "2026-12-01", rankingSource: "", conferences: [noURL])
    try validCatalog.validate()
    try check(true, "手动添加会议允许留空官网链接")

    let httpOnly = Shixu.Conference(id: "custom-2", name: "BadURL", year: 2027, field: "", meeting: "", source: "http://example.com", note: "", milestones: [])
    let badCatalog = Shixu.Catalog(version: 1, verifiedOn: "2026-12-01", rankingSource: "", conferences: [httpOnly])
    try check((try? badCatalog.validate()) == nil, "非 HTTPS 官网链接仍被校验拦截")

    var fieldDraft = noURL
    fieldDraft.field = "计算机网络"
    let fieldEdited = try noURL.applyingEdits(fieldDraft, from: noURL)
    try check(fieldEdited.field == "计算机网络", "编辑会议可保存自定义研究领域")

    // CCFDDL directory listing + multi-round selection + conference creation
    let dirJSON = """
      {"conferences":[
        {"title":"SIGCOMM","description":"ACM SIGCOMM Conference","sub":"NW","rank":{"ccf":"A"},
         "confs":[{"year":2027,"timezone":"AoE","link":"http://insecure.example.com","date":"August 2027","place":"Sydney",
                   "timeline":[{"abstract_deadline":"2027-01-20 23:59:59","deadline":"2027-01-27 23:59:59"}]}]},
        {"title":"OOPSLA","description":"Object-Oriented Programming","sub":"SE","rank":{"ccf":"A"},
         "confs":[{"year":2027,"timezone":"UTC","link":"https://2027.splashcon.org/",
                   "timeline":[
                     {"deadline":"2026-10-15 23:59:59","comment":"Round 1"},
                     {"deadline":"2027-04-01 23:59:59","comment":"Round 2"},
                     {"deadline":"2027-07-01 23:59:59","comment":"Round 3"}
                   ]}]}
      ]}
      """
    let feed = try JSONDecoder().decode(CCFDDL.Feed.self, from: Data(dirJSON.utf8))
    let items = CCFDDL.directoryItems(from: feed, now: now)
    try check(items.count == 2 && items[0].title == "SIGCOMM" && items[0].fieldName == "计算机网络" && items[0].ccfRank == "A",
              "CCFDDL 目录解析方向与等级并按最近截稿排序")

    let sigcomm = CCFDDL.makeConference(from: items[0].series, now: now)
    try check(sigcomm.field == "计算机网络" && sigcomm.source == "" && sigcomm.milestones.count == 2,
              "从目录关注会议自动带入中文领域与双阶段截稿，非 HTTPS 链接安全置空")

    let oopsla = CCFDDL.makeConference(from: items[1].series, now: now)
    try check(oopsla.milestones.first?.date == date("2027-04-01T23:59:59Z") &&
              oopsla.milestones.first?.original.contains("Round 2") == true,
              "多轮次会议自动选择最近的未来一轮并保留轮次说明")

    let dirCatalog = Shixu.Catalog(version: 1, verifiedOn: "2026-12-01", rankingSource: "", conferences: [sigcomm, oopsla])
    try dirCatalog.validate()
    try check(true, "从 CCFDDL 目录导入的会议通过完整数据校验")
  }

  private static func testAwakeReminders(_ check: (Bool, String) throws -> Void) throws {
    func date(_ text: String) -> Date { Shixu.parseDate(text)! }
    let due = date("2027-03-10T12:00:00Z")
    let supplement = date("2027-03-13T12:00:00Z")
    let day: TimeInterval = 86400
    var iccv = Shixu.Conference(id: "iccv27", name: "ICCV", year: 2027, field: "视觉", meeting: "", source: "https://example.com/", note: "", milestones: [])
    let original = Shixu.Catalog(version: 1, verifiedOn: "2026-11-24", rankingSource: "", conferences: [iccv])
    iccv.milestones = [
      .init(id: "test-paper", title: "全文截稿", due: "2027-03-10T12:00:00Z", original: "UTC"),
      .init(id: "test-supplement", title: "补充材料", due: "2027-03-13T12:00:00Z", original: "UTC")
    ]
    var d = ReminderData(catalog: original, subscriptions: [])
    d.language = .zhHans
    d.timeZonePreference = .beijing
    d.reminderDays = [7, 3, 1]
    d.muted = ["unrelated"]
    d.adoptAwakeReminders()
    try check(d.reminderDays == [30, 7, 1] && d.muted == ["unrelated"] && d.reminderLedger == ReminderLedger(),
              "旧配置只迁移提前天数，不重发已知会议的公布提醒")
    d.catalog.conferences = [iccv]
    let published = due.addingTimeInterval(-45 * day)
    d.reminderLedger?.pendingAnnouncements = ReminderPlanner.firstPublication(original, d.catalog, now: published)
    func ready(_ at: Date, awake: Bool = true) -> [ReminderEvent] {
      ReminderPlanner.ready(d, now: at, awake: awake)
    }
    try check(ready(published, awake: false).isEmpty, "休眠或锁屏时不发首次公布通知")
    let notice = ready(published)
    try check(notice.count == 1 && notice.first?.announcement == iccv.id && notice.first?.title == "ICCV 2027 投稿时间公布了",
              "恢复使用时通知首次导入的截稿日期")
    d.reminderLedger?.record(notice[0], now: published)
    try check(ready(published).isEmpty && d.reminderLedger?.pendingAnnouncements.isEmpty == true,
              "公布通知发过即去重，早于 30 天不发临近提醒")
    let thirty = due.addingTimeInterval(-30 * day)
    let seven = due.addingTimeInterval(-7 * day)
    let one = due.addingTimeInterval(-day)
    try check(ready(thirty).map(\.title) == ["ICCV 2027 还有 30 天截稿"] &&
              ready(seven).map(\.title) == ["ICCV 2027 还有 7 天截稿"] &&
              ready(one).map(\.title) == ["ICCV 2027 即将截稿！"], "全文的 30、7、1 天窗口各用相应文案")
    let resumed = due.addingTimeInterval(-5 * day)
    let caughtUp = ready(resumed)
    try check(ready(thirty, awake: false).isEmpty && ready(seven, awake: false).isEmpty &&
              caughtUp.map(\.title) == ["ICCV 2027 还有 5 天截稿"], "睡过 30/7 天阈值只补最近窗口，使用真实剩余天数")
    d.reminderLedger?.record(caughtUp[0], now: resumed)
    d = try JSONCodec.decoder.decode(ReminderData.self, from: JSONCodec.encoder.encode(d))
    try check(ready(resumed.addingTimeInterval(600)).isEmpty && ready(one).count == 1,
              "重启后同一窗口不重发，进入下一窗口仍会提醒")
    try check(ready(due).isEmpty && ready(supplement.addingTimeInterval(-day)).map(\.title) == ["ICCV 2027 补充材料即将截稿！"],
              "全文截止不补发，补充材料只提前 1 天")

    let ijcaiAbstractDue = date("2027-01-05T11:59:59Z")
    let ijcaiPaperDue = date("2027-01-12T11:59:59Z")
    let ijcai = Shixu.Conference(
      id: "ijcai2027", name: "IJCAI", year: 2027, field: "人工智能", meeting: "",
      source: "https://2027.ijcai.org/", note: "",
      milestones: [
        .init(id: "ijcai27-abstract", title: "摘要注册", due: "2027-01-05T11:59:59Z", original: "AoE"),
        .init(id: "ijcai27-paper", title: "全文截稿", due: "2027-01-12T11:59:59Z", original: "AoE")
      ],
      submissionStages: [
        .init(id: "abstract", label: "摘要注册", milestoneID: "ijcai27-abstract", note: ""),
        .init(id: "paper", label: "全文截稿", milestoneID: "ijcai27-paper", note: "")
      ]
    )
    var absData = ReminderData(catalog: .init(version: 1, verifiedOn: "2026-12-08", rankingSource: "", conferences: [ijcai]), subscriptions: [])
    absData.language = .zhHans
    absData.timeZonePreference = .beijing
    absData.reminderLedger = ReminderLedger()
    let absAt29 = date("2026-12-08T06:16:00Z")
    let absEvents29 = ReminderPlanner.ready(absData, now: absAt29, awake: true)
    try check(absEvents29.map(\.title) == ["IJCAI 2027 摘要注册还有 29 天"] &&
              absEvents29.first?.deadline == ijcaiAbstractDue &&
              ReminderPlanner.ready(absData, now: absAt29, awake: false).isEmpty,
              "摘要注册进入 30 天窗口时独立提醒，未到全文 30 天时不提前触发全文")
    try check(ReminderPlanner.ready(absData, now: ijcaiAbstractDue.addingTimeInterval(-30 * day), awake: true).map(\.title) == ["IJCAI 2027 摘要注册还有 30 天"] &&
              ReminderPlanner.ready(absData, now: ijcaiAbstractDue.addingTimeInterval(-7 * day), awake: true).map(\.title) == ["IJCAI 2027 摘要注册还有 7 天", "IJCAI 2027 还有 14 天截稿"] &&
              ReminderPlanner.ready(absData, now: ijcaiAbstractDue.addingTimeInterval(-day), awake: true).map(\.title) == ["IJCAI 2027 摘要注册即将截止！", "IJCAI 2027 还有 8 天截稿"],
              "摘要注册同样支持 30、7、1 天窗口并与全文分别计算")
    absData.reminderLedger?.record(absEvents29[0], now: absAt29)
    try check(ReminderPlanner.ready(absData, now: absAt29.addingTimeInterval(3600), awake: true).isEmpty &&
              ReminderPlanner.ready(absData, now: ijcaiPaperDue.addingTimeInterval(-30 * day), awake: true).map(\.title) == ["IJCAI 2027 还有 30 天截稿"],
              "摘要 30 天提醒发过即去重，不影响后续全文 30 天提醒")
    var absToggleData = absData
    absToggleData.reminderLedger = ReminderLedger()
    absToggleData.reminderDays = [7, 1]
    try check(ReminderPlanner.ready(absToggleData, now: absAt29, awake: true).isEmpty &&
              ReminderPlanner.ready(absToggleData, now: ijcaiAbstractDue.addingTimeInterval(-7 * day), awake: true).map(\.title) == ["IJCAI 2027 摘要注册还有 7 天"],
              "关闭 30 天选项会同步关闭摘要与全文的 30 天提醒")
    absToggleData.reminderDays = [30, 7, 1]
    absToggleData.language = .en
    try check(ReminderPlanner.ready(absToggleData, now: absAt29, awake: true).map(\.title) == ["IJCAI 2027 Abstract / Reg. due in 29 days"] &&
              ReminderPlanner.ready(absToggleData, now: ijcaiAbstractDue.addingTimeInterval(-day), awake: true).first?.title == "IJCAI 2027 Abstract / Reg. due soon!",
              "英文摘要提醒在多天与 1 天窗口使用正确文案")

    var subscription = Subscription()
    subscription.name = "Codex"
    subscription.timeZone = "Asia/Shanghai"
    subscription.nextRenewal = date("2027-03-19T20:30:00+08:00")
    d.subscriptions = [subscription]
    let tooEarly = date("2027-03-18T19:00:00+08:00")
    let dayBefore = date("2027-03-18T21:30:00+08:00")
    let hourBefore = date("2027-03-19T19:30:00+08:00")
    let fifteenBefore = date("2027-03-19T20:15:00+08:00")
    let renewalNotice24h = ready(dayBefore)
    try check(ready(tooEarly).isEmpty && ready(dayBefore, awake: false).isEmpty &&
              renewalNotice24h.map(\.title) == ["Codex 还有 23 小时到期"] &&
              renewalNotice24h.first?.body.contains("3月19日 20:30") == true,
              "订阅按精确时刻进入 24 小时窗口后唤醒提醒并展示几点几分")
    d.reminderLedger?.record(renewalNotice24h[0], now: dayBefore)
    try check(ready(dayBefore.addingTimeInterval(3600)).isEmpty, "同一提醒窗口内不重复推送")

    let renewalNotice1h = ready(hourBefore)
    try check(renewalNotice1h.map(\.title) == ["Codex 还有 1 小时到期！"] &&
              renewalNotice1h.first?.body.contains("3月19日 20:30") == true,
              "进入 1 小时窗口时按精确时刻再次提醒")
    d.reminderLedger?.record(renewalNotice1h[0], now: hourBefore)
    try check(ready(fifteenBefore).isEmpty, "未开启 15 分钟提前量时不触发 15 分钟提醒")

    d.subscriptionLeadMinutes = [1440, 60, 15]
    let renewalNotice15m = ready(fifteenBefore)
    try check(renewalNotice15m.map(\.title) == ["Codex 还有 15 分钟到期！"],
              "开启 15 分钟提前量后按精确分钟触发最终提醒")
    d.reminderLedger?.record(renewalNotice15m[0], now: fifteenBefore)
    try check(ready(subscription.nextRenewal).isEmpty && subscription.needsRenewalDecision(at: subscription.nextRenewal),
              "达到精确到期时刻后不再发提前通知，并出现续费确认")

    var catchUpData = d
    catchUpData.reminderLedger = ReminderLedger()
    catchUpData.subscriptionLeadMinutes = [1440, 60]
    let wokenLate = date("2027-03-19T19:50:00+08:00")
    let catchUpEvents = ReminderPlanner.ready(catchUpData, now: wokenLate, awake: true)
    try check(catchUpEvents.count == 1 && catchUpEvents[0].title == "Codex 还有 40 分钟到期！",
              "睡过 24 小时与 1 小时节点后只补发最近窗口且显示真实剩余分钟")

    catchUpData.language = .en
    let enSubEvents = ReminderPlanner.ready(catchUpData, now: hourBefore, awake: true)
    try check(enSubEvents.count == 1 && enSubEvents[0].title == "Codex due in 1 hour!" && enSubEvents[0].body.contains("Mar 19, 20:30"),
              "英文订阅通知精确展示小时与具体时刻")
  }

  private static func testV110Features(_ check: (Bool, String) throws -> Void) throws {
    func date(_ text: String) -> Date { Shixu.parseDate(text)! }
    let now = date("2026-12-01T00:00:00Z")

    // 1. Language, TimeZone & Subscription Lead Time preference persistence
    var prefs = ReminderData(catalog: Shixu.Catalog(version: 1, verifiedOn: "2026-12-01", rankingSource: "", conferences: []), subscriptions: [])
    prefs.language = .en
    prefs.timeZonePreference = .beijing
    prefs.subscriptionLeadMinutes = [1440, 60, 15]
    let encodedPrefs = try JSONCodec.encoder.encode(prefs)
    let decodedPrefs = try JSONDecoder().decode(ReminderData.self, from: encodedPrefs)
    try check(decodedPrefs.language == .en && decodedPrefs.timeZonePreference == .beijing && decodedPrefs.subscriptionLeadMinutes == [1440, 60, 15],
              "语言、时区与订阅提前提醒偏好可持久化往返")

    let unnormalized = date("2027-03-19T20:30:47+08:00")
    let normalized = Subscription.normalizedToMinute(unnormalized, in: Shixu.beijing)
    try check(Shixu.dateText(normalized, "yyyy-MM-dd HH:mm:ss", timeZone: Shixu.beijing) == "2027-03-19 20:30:00",
              "订阅时间保存时自动归零秒数保持精确到分")

    // 2. Bilingual ReminderPlanner formatting and timezone display
    let conf = Shixu.Conference(
      id: "cvpr-2027",
      name: "CVPR",
      year: 2027,
      field: "计算机视觉",
      meeting: "",
      source: "https://example.com/",
      note: "",
      milestones: [.init(id: "cvpr-paper", title: "全文截稿", due: "2026-12-08T00:00:00Z", original: "UTC")]
    )
    var enData = ReminderData(catalog: .init(version: 1, verifiedOn: "2026-12-01", rankingSource: "", conferences: [conf]), subscriptions: [])
    enData.language = .en
    enData.timeZonePreference = .beijing
    let enEvents = ReminderPlanner.ready(enData, now: now, awake: true)
    try check(enEvents.count == 1 && enEvents[0].title == "CVPR 2027 paper due in 7 days" && enEvents[0].body.contains("Full Paper") && enEvents[0].body.contains("UTC+8") && enEvents[0].body.contains("Dec 8, 08:00"),
              "英文与北京时间通知文案及时间格式化正确")

    // 3. Explicit track / round selection, duplicate comment dedup, and stale abstract cleanup
    let multiTrackJSON = """
      {"conferences":[
        {"title":"OOPSLA","description":"Object-Oriented Programming","sub":"SE","rank":{"ccf":"A"},
         "confs":[{"year":2027,"timezone":"UTC","link":"https://2027.splashcon.org/",
                   "timeline":[
                     {"abstract_deadline":"2027-03-25 23:59:59","deadline":"2027-04-01 23:59:59","comment":"Round 2"},
                     {"deadline":"2027-07-01 23:59:59","comment":"Round 3"},
                     {"deadline":"2027-09-01 23:59:59","comment":"Round 3"}
                   ]}]}
      ]}
      """
    let feed = try JSONDecoder().decode(CCFDDL.Feed.self, from: Data(multiTrackJSON.utf8))
    let options = CCFDDL.trackOptions(for: "OOPSLA", year: 2027, in: feed)
    try check(options.count == 3 && options[0].label == "Round 2" && options[1].label == "Round 3" && options[2].label == "Round 3 (2)",
              "CCFDDL 多轮次/Track 选项解析完整并自动去重")

    var oopsla = CCFDDL.makeConference(from: feed.conferences[0], now: now)
    try check(oopsla.milestones.count == 2, "默认轮次带入摘要与全文双节点")
    CCFDDL.applySelectedTrack("Round 3", from: feed, to: &oopsla, now: now)
    try check(oopsla.track == "Round 3" &&
              oopsla.milestones.count == 1 &&
              oopsla.milestones.first(where: { $0.id.hasSuffix("-paper") })?.date == date("2027-07-01T23:59:59Z"),
              "切换至无摘要轮次时更新全文并清理旧摘要节点")

    let mergedCatalog = try CCFDDL.merge(feed, into: Shixu.Catalog(version: 1, verifiedOn: "2026-12-01", rankingSource: "", conferences: [oopsla]), now: now)
    try check(mergedCatalog.conferences[0].track == "Round 3" &&
              mergedCatalog.conferences[0].milestones.first(where: { $0.id.hasSuffix("-paper") })?.date == date("2027-07-01T23:59:59Z"),
              "同步 CCFDDL 时保留已选轮次而不会回退到默认轮次")

    // 4. English stage keyword resolution
    let enConf = Shixu.Conference(
      id: "en-custom-1", name: "SIGGRAPH", year: 2027, field: "Graphics", meeting: "", source: "", note: "",
      milestones: [
        .init(id: "en-abs", title: "Abstract Registration", due: "2027-01-10T23:59:00Z", original: "UTC"),
        .init(id: "en-pap", title: "Full Paper", due: "2027-01-17T23:59:00Z", original: "UTC"),
        .init(id: "en-sup", title: "Supplementary Material", due: "2027-01-24T23:59:00Z", original: "UTC")
      ]
    )
    let resolvedEnStages = Shixu.resolvedSubmissionStages(enConf)
    try check(resolvedEnStages.first(where: { $0.id == "abstract" })?.milestoneID == "en-abs" &&
              resolvedEnStages.first(where: { $0.id == "paper" })?.milestoneID == "en-pap" &&
              resolvedEnStages.first(where: { $0.id == "supplement" })?.milestoneID == "en-sup",
              "英文手动阶段名称正确映射到摘要/全文/补充材料")

    // 5. ICS calendar export & JSON backup validation
    let ics = Shixu.exportICS(enData.deadlines, now: now, lang: .en, timeZone: Shixu.beijing, tzLabel: "UTC+8")
    try check(ics.contains("BEGIN:VCALENDAR") && ics.contains("SUMMARY:CVPR 2027 · Full Paper") && ics.contains("DTSTART:20261208T000000Z"),
              "导出 ICS 日历格式与双语文案正确")

    let validatedBackup = try ReminderStore.decodeAndValidateBackup(from: encodedPrefs)
    try check(validatedBackup.language == .en && validatedBackup.reminderLedger != nil,
              "备份导入校验并补齐提醒账本")
    try check((try? ReminderStore.decodeAndValidateBackup(from: Data("{\"schemaVersion\":99}".utf8))) == nil,
              "损坏或未知版本的备份导入被安全拦截")

    let published = Data(#"{"tag_name":"v1.0.0","html_url":"https://github.com/WHG980624/DeadLine/releases/tag/v1.0.0"}"#.utf8)
    try check(ReminderStore.releaseStatus(404, Data(), current: "1.0.0") == .noRelease &&
              ReminderStore.releaseStatus(503, Data(), current: "1.0.0") == .failed &&
              ReminderStore.releaseStatus(200, Data(), current: "1.0.0") == .failed &&
              ReminderStore.releaseStatus(200, published, current: "1.0.0") == .upToDate("1.0.0") &&
              ReminderStore.releaseStatus(200, published, current: "0.9.0") ==
                .available(tag: "v1.0.0", url: URL(string: "https://github.com/WHG980624/DeadLine/releases/tag/v1.0.0")!),
              "检查更新区分暂无正式版、网络异常、当前版本与可用更新")

    // 6. Semantic version comparison including prerelease suffixes
    try check(ReminderStore.isVersion("v1.1.0", newerThan: "1.0.0") &&
              ReminderStore.isVersion("v1.2.0", newerThan: "1.1.0") &&
              !ReminderStore.isVersion("1.1.0", newerThan: "1.1.0") &&
              !ReminderStore.isVersion("v1.1.0-rc.2", newerThan: "1.1.0") &&
              !ReminderStore.isVersion("v1.0.9", newerThan: "1.1.0"),
              "版本更新语义比较正确（含预发布后缀）")
  }
}
