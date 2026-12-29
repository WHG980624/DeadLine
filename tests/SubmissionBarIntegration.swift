import Foundation

// Isolated preferences. This test never opens a website or posts a notification.
@main @MainActor private enum SubmissionBarIntegration {
  static func main() async throws {
    func check(_ ok: Bool, _ description: String) throws {
      guard ok else { throw AppError.invalid(description) }
      print("PASS \(description)")
    }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("submission-bar-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let newUser = SubmissionBar(root: root, connected: [])
    try check(newUser.order.isEmpty && newUser.selected == nil && newUser.available.count == 7,
              "new users choose their own platforms")
    try check(!newUser.select(.openReview) && !newUser.remove(.wiley), "navigation alone never pins a platform")
    try check(newUser.add(.wiley) && newUser.add(.cmt) && newUser.add(.wiley) &&
              newUser.order == [.wiley,.cmt] && newUser.selected == .wiley, "add in any order without duplicates")
    let restored = SubmissionBar(root: root, connected: [.openReview, .ieee])
    try check(restored.selected == .wiley && restored.order == [.wiley,.cmt], "platform choices survive a restart before sign-in")
    for service in restored.available { restored.add(service) }
    for service in ReviewPlatform.allCases {
      try check(restored.select(service) && restored.visible.contains(service) && restored.visible.count == 3 &&
                restored.overflow.count == 4 && Set(restored.visible + restored.overflow).count == 7,
                "\(service.rawValue) selectable from a full bar")
    }
    try check(restored.moveFirst(.elsevier) && restored.visible.first == .elsevier &&
              restored.selected == .elsevier, "move a platform to the front")
    for service in restored.order { restored.remove(service) }
    let empty = SubmissionBar(root: root, connected: [.openReview, .ieee])
    try check(empty.order.isEmpty && empty.selected == nil, "removing every platform is persistent")

    let old = root.appendingPathComponent("v14")
    let time = Date(timeIntervalSince1970: 1_800_000_000)
    let first = ReviewMonitor(root: old)
    let paper = ReviewPaper(id: "demo", venue: "CVPR", domain: "test", title: "Demo", entries: [],
      manual: ReplyDeadline(kind: .rebuttal, date: time.addingTimeInterval(300), start: time))
    _ = await first.refresh(force: true, now: time) { ReviewSnapshot(profile: "~Author1", papers: [paper]) }
    let second = ReviewMonitor(root: old, platform: .ieee)
    _ = await second.refresh(force: true, now: time) { ReviewSnapshot(profile: "ieee:" + second.board.session.uuidString, papers: []) }
    var data = ReminderData(catalog: .init(version:1,verifiedOn:"2026-12-29",rankingSource:"",conferences:[]),subscriptions:[])
    data.reminderLedger = ReminderLedger()
    try JSONCodec.encoder.encode(data).write(to: old.appendingPathComponent("state.json"))
    let store = ReminderStore(root: old)
    try check(!store.blocked && store.submissionBar.order == [.openReview,.ieee] &&
              store.selectedPlatform == .openReview && store.reviewMonitors.count == 2, "migrate only previously connected accounts")
    let saved = try Data(contentsOf: first.file)
    store.submissionBar.remove(.openReview)
    try check(store.selectedPlatform == .ieee && store.reviewMonitors.map(\.platform) == [.ieee],
              "removal excludes the platform from checks, reminders and counts")
    try check(!(await store.refreshSubmissions(for: store.openReview, force:true)), "removed platforms cannot start a refresh")
    let relaunched = ReminderStore(root: old)
    try check(relaunched.submissionBar.order == [.ieee] && relaunched.openReview.board.session == first.board.session,
              "a retained login does not cause an unpinned tab to reappear")
    relaunched.submissionBar.add(.openReview)
    let unchanged = try Data(contentsOf: first.file)
    try check(relaunched.submissions.board.papers.first?.manual == paper.manual &&
              unchanged == saved && relaunched.submissionBar.order == [.ieee,.openReview], "re-adding preserves login, papers and deadlines")
    let damaged = root.appendingPathComponent("submission-bar.json")
    let bytes = Data("broken".utf8)
    try bytes.write(to: damaged)
    let blocked = SubmissionBar(root:root, connected:[.ieee])
    let added = blocked.add(.cmt)
    let retained = try Data(contentsOf: damaged)
    try check(blocked.blocked && blocked.order.isEmpty && !added && retained == bytes, "a damaged preference cannot silently enable a service")
  }
}
