import AppKit
import SwiftUI
import UserNotifications

enum MenuIcon {
  static func hourglass()->NSImage {
    let image=NSImage(systemSymbolName:"hourglass",accessibilityDescription:"DeadLine")!
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize:15,weight:.regular))!
    image.isTemplate=true;image.accessibilityDescription="DeadLine";return image
  }
}
@MainActor final class AppDelegate:NSObject,NSApplicationDelegate,UNUserNotificationCenterDelegate {
  let store=ReminderStore()
  var status:NSStatusItem!
  let popover=NSPopover()
  var ticker:Timer?
  var feedTicker:Timer?
  private var awake = true
  private var sessionAvailable: Bool {
    guard awake, CGDisplayIsAsleep(CGMainDisplayID()) == 0,
          let session = CGSessionCopyCurrentDictionary() as? [String: Any],
          session[kCGSessionOnConsoleKey as String] as? Bool == true else { return false }
    return session["CGSSessionScreenIsLocked"] as? Bool != true
  }
  func applicationDidFinishLaunching(_ notification:Notification) {
    NSApp.setActivationPolicy(.accessory)
    if UserDefaults.standard.object(forKey:"NSStatusItem Preferred Position ShixuStatus") == nil {
      UserDefaults.standard.set(0,forKey:"NSStatusItem Preferred Position ShixuStatus")
    }
    status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    status.autosaveName="ShixuStatus";status.isVisible=true
    if let button=status.button {
      button.image=MenuIcon.hourglass();button.imagePosition = .imageOnly;button.title=""
      button.setAccessibilityLabel("DeadLine")
      button.target=self;button.action=#selector(togglePopover)
    }
    popover.behavior = .transient;popover.contentSize=NSSize(width:360,height:480)
    popover.contentViewController=NSHostingController(rootView:RootView(store:store))
    EditorPresenter.shared.closePopover={ [weak self] in self?.popover.performClose(nil) }
    EditorPresenter.shared.showPopover={ [weak self] in self?.togglePopover() }
    EditorPresenter.shared.resizePopover={ [weak self] size in
      guard let self,abs(self.popover.contentSize.height-size.height)>0.5 || abs(self.popover.contentSize.width-size.width)>0.5 else {return}
      self.popover.contentSize=size
      self.updateStatus()
    }
    store.onChange={ [weak self] in self?.updateStatus() }
    store.canDeliverReminders = { [weak self] in self?.sessionAvailable ?? false }
    ReminderNotifications.center.delegate=self
    ticker=Timer.scheduledTimer(withTimeInterval:30,repeats:true) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        self.store.now=Date();self.updateStatus()
        if self.sessionAvailable {
          self.store.refreshSubmissionFeeds()
          await self.store.refreshQuotaFeeds()
        }
        await self.store.refreshNotifications()
      }
    }
    feedTicker=Timer.scheduledTimer(withTimeInterval:900,repeats:true) { [weak self] _ in
      Task { @MainActor in await self?.store.refreshConferenceFeed() }
    }
    let workspace = NSWorkspace.shared.notificationCenter
    workspace.addObserver(self,selector:#selector(sleeping),name:NSWorkspace.willSleepNotification,object:nil)
    workspace.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
    for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
      workspace.addObserver(self,selector:#selector(pauseQuota),name:name,object:nil)
    }
    let distributed = DistributedNotificationCenter.default()
    distributed.addObserver(self, selector: #selector(pauseQuota), name: .init("com.apple.screenIsLocked"), object: nil)
    distributed.addObserver(self, selector: #selector(resumedUse), name: .init("com.apple.screenIsUnlocked"), object: nil)
    for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
      workspace.addObserver(self,selector:#selector(resumedUse),name:name,object:nil)
    }
    updateStatus()
    Task { await store.refreshNotifications(requestPermission:true) }
    Task { await store.refreshConferenceFeed() }
    if sessionAvailable {
      Task { await store.refreshQuotaFeeds() }
      store.refreshSubmissionFeeds()
    }
    if CommandLine.arguments.contains("--show-submissions") {
      store.section = ReviewBoard.section
      EditorPresenter.shared.management(store: store)
    } else if CommandLine.arguments.contains("--show") { EditorPresenter.shared.management(store:store) }
    if CommandLine.arguments.contains("--show-popover") {DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {self.togglePopover()}}
  }
  func updateStatus() {
    let count = store.attentionCount
    let nextConf = Shixu.conferenceTimeline(store.data.catalog, now: store.now)
      .first(where: { $0.group == .upcoming && $0.date != nil && !store.data.muted.contains($0.id) })
    var parts = ["DeadLine"]
    if let nextConf, let due = nextConf.date {
      let remain = Shixu.compactCountdown(due, now: store.now, lang: store.lang)
      parts.append("\(nextConf.conference.displayName) (\(remain))")
    }
    if count > 0 || parts.count == 1 {
      parts.append(store.lang.isChinese ? "\(count) 项近期提醒" : "\(count) due soon")
    }
    status?.button?.toolTip = parts.joined(separator: " · ")
    if let button=status?.button {
      let r=button.window?.frame ?? .zero
      let report:[String:Any]=["statusVisible":status.isVisible,"statusFrame":[r.origin.x,r.origin.y,r.width,r.height],"icon":"hourglass","title":button.title,"popoverSize":[popover.contentSize.width,popover.contentSize.height],"conferences":store.data.catalog.conferences.count,"subscriptions":store.data.subscriptions.count]
      try? JSONSerialization.data(withJSONObject:report,options:.sortedKeys).write(to:ReminderStore.directory.appendingPathComponent("menu-bar-status.json"),options:.atomic)
    }
  }
  @objc func pauseQuota() { store.invalidateQuotaSession() }
  @objc func sleeping() { awake = false; pauseQuota() }
  @objc func wake() {
    awake = true
    resumedUse()
    Task { await store.refreshConferenceFeed() }
  }
  @objc func resumedUse() {
    store.now=Date();updateStatus()
    store.refreshSubmissionFeeds()
    Task {
      if sessionAvailable { await store.refreshQuotaFeeds() }
      await store.refreshNotifications()
    }
  }
  @objc func togglePopover() {
    guard let button=status.button else{return}
    if popover.isShown {popover.performClose(nil)} else {
      store.now=Date();NSApp.activate(ignoringOtherApps:true)
      popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
      Task {await store.refreshNotifications()}
      updateStatus()
    }
  }
  func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {if !popover.isShown {togglePopover()};return false}
  func application(_ application:NSApplication,open urls:[URL]) {
    if urls.contains(where:{$0.scheme=="shixu-reminders"}) {
      if urls.contains(where:{$0.host=="manage"}) {EditorPresenter.shared.management(store:store)}
      else if !popover.isShown {togglePopover()}
    }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
  nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completion:@escaping(UNNotificationPresentationOptions)->Void) {completion([.banner,.sound,.list])}
  nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completion:@escaping()->Void) {
    Task { @MainActor in
      self.store.section=response.notification.request.content.userInfo["section"] as? Int ?? 0
      if self.store.section == ReviewBoard.section {
        let platform = response.notification.request.content.userInfo["reviewPlatform"] as? String
        let target = platform.flatMap(ReviewPlatform.init(rawValue:)) ?? .openReview
        if self.store.submissionBar.select(target) {
          let route = response.notification.request.content.userInfo["submission"] as? String
          self.store.submissions.focus = route.flatMap(UUID.init(uuidString:))
          if let id = self.store.submissions.focus { self.store.submissions.markRead(id) }
        }
      }
      EditorPresenter.shared.management(store:self.store);completion()
    }
  }
}
@main @MainActor enum Entry {
  static func main() {
    if CommandLine.arguments.contains("--self-test") {
      do {try SelfTests.run();exit(0)} catch {fputs("\(error)\n",stderr);exit(1)}
    }
    let actions=["--status","--sync-notifications","--test-notification","--test-status","--test-clear"]
    if let action=CommandLine.arguments.dropFirst().first,actions.contains(action) {
      Task { @MainActor in
        do {
          if action=="--sync-notifications" {
            throw AppError.invalid("DeadLine 常驻时会自动检查提醒；请打开 DeadLine 菜单。")
          } else if action=="--test-notification" {
            let content=UNMutableNotificationContent();content.title="DeadLine 提醒已准备好";content.body="会议和订阅提醒已就绪。";content.sound = .default
            try await ReminderNotifications.center.add(UNNotificationRequest(identifier:"shixu-test",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:4,repeats:false)))
          } else if action=="--test-clear" {
            ReminderNotifications.center.removePendingNotificationRequests(withIdentifiers:["shixu-test"])
            ReminderNotifications.center.removeDeliveredNotifications(withIdentifiers:["shixu-test"])
          }
          var report=await ReminderNotifications.status()
          if action=="--test-status" {report["testDelivered"]=await ReminderNotifications.center.deliveredNotifications().contains{$0.request.identifier=="shixu-test"}}
          FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]));print();exit(0)
        } catch {fputs("\(error)\n",stderr);exit(1)}
      }
      RunLoop.main.run();return
    }
    let app=NSApplication.shared;let delegate=AppDelegate();app.delegate=delegate;app.run()
    withExtendedLifetime(delegate) {}
  }
}
