import SwiftUI
import WebKit

@MainActor
extension EditorPresenter {
  func submissionWebsite(store: ReminderStore, platform: ReviewPlatform, url: URL? = nil) {
    closePopover?()
    ReviewSiteWindow.forPlatform(platform).open(store: store, platform: platform, url: url)
  }

  func replyDeadline(store: ReminderStore, paper: ReviewPaper) {
    present(ReplyDeadlineEditor(store: store, paper: paper) { [weak self] in
      self?.window?.close()
      self?.management(store: store)
    }, title: store.lang.isChinese ? "回复期限" : "Response deadline", size: .init(width: 422, height: 388))
  }
}

@MainActor final class ReviewSiteWindow: NSObject, NSWindowDelegate {
  private static let windows = Dictionary(uniqueKeysWithValues: ReviewPlatform.allCases.map { ($0, ReviewSiteWindow()) })
  static func forPlatform(_ platform: ReviewPlatform) -> ReviewSiteWindow { windows[platform]! }
  private var window: NSWindow?
  private weak var browser: SubmissionBrowser?
  private weak var activeMonitor: ReviewMonitor?

  func open(store: ReminderStore, platform: ReviewPlatform, url: URL?) {
    guard store.submissionBar.order.contains(platform) else { return }
    let monitor = store.monitor(for: platform)
    if let window, window.isVisible || window.isMiniaturized {
      if window.isMiniaturized { window.deminiaturize(nil) }
      window.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      return
    }
    guard !monitor.clearing, !monitor.blocked else { return }
    let site = monitor.website()
    if let url, !site.allows(url) { return }
    let area = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1100, height: 820)
    let rect = NSRect(x: 0, y: 0, width: min(980, area.width - 30), height: min(750, area.height - 70))
    let w = window ?? NSWindow(contentRect: rect, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                               backing: .buffered, defer: false)
    w.title = "DeadLine  ·  \(monitor.platform.rawValue)"
    w.isReleasedWhenClosed = false
    w.delegate = self
    w.minSize = NSSize(width: 580, height: 460)
    let content = NSHostingView(rootView: ReviewSiteView(store: store, site: site, url: url))
    content.sizingOptions = []
    w.contentView = content
    activeMonitor = monitor
    browser = site
    if window == nil { w.center() }
    window = w
    w.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func close(for monitor: ReviewMonitor? = nil) {
    if let monitor, activeMonitor !== monitor { return }
    window?.close()
  }
  func windowWillClose(_ notification: Notification) {
    browser?.onOriginChange = nil
    browser?.onSignedIn = nil
    browser?.onLoadFailure = nil
    browser?.onProgress = nil
    window?.contentView = nil
    window = nil
    if let monitor = activeMonitor, monitor.board.account == nil, !monitor.busy, !monitor.clearing {
      Task { await monitor.disconnect() }
    }
  }
}

private struct OfficialWebsite: NSViewRepresentable {
  let site: SubmissionBrowser
  func makeNSView(context: Context) -> WKWebView { site.web }
  func updateNSView(_ nsView: WKWebView, context: Context) {}
}

private struct ReviewSiteView: View {
  let store: ReminderStore
  let site: SubmissionBrowser
  let url: URL?
  @State private var failed = false
  @State private var progress: Double?
  @State private var tried = false
  @State private var connected = false
  private var zh: Bool { store.lang.isChinese }
  private var monitor: ReviewMonitor { store.monitor(for: site.platform) }
  @State private var origin = ""

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Label(origin.isEmpty ? (site.platform.portal.host ?? "") : origin, systemImage: "lock").font(.headline).lineLimit(1)
        if failed {
          Text(site.pageError?.text(store.lang, platform: site.platform) ??
               (zh ? "官网暂时无法加载，请稍后重试。" : "Couldn't load page. Please try again."))
            .foregroundStyle(Palette.warning)
        } else if monitor.busy {
          ProgressView().controlSize(.small)
          Text(zh ? "同步投稿中…" : "Syncing…")
        } else if progress != nil {
          Text(zh ? "正在加载官网…" : "Loading website…").foregroundStyle(.secondary)
        } else if tried, let issue = monitor.issue {
          Text(issue.text(store.lang, platform: site.platform)).foregroundStyle(Palette.warning)
        } else if connected {
          Text(zh ? "已同步" : "Up to date").foregroundStyle(Palette.accent)
        } else if url == nil {
          if site.platform.experimental {
            Text(site.platform.instructions(zh: zh)).foregroundStyle(.secondary)
          } else if site.platform == .ieee {
            Text(zh ? "登录后进入 My Manuscripts。若未自动返回，点同步投稿。" :
                 "Sign in and open My Manuscripts, then sync.").foregroundStyle(.secondary)
          } else {
            Text(zh ? "请直接在官网登录。登录后如未自动返回，请点右侧同步。" :
                 "Sign in on OpenReview. Click Sync if this window stays open.").foregroundStyle(.secondary)
          }
        }
        Spacer()
        Button(zh ? "重新加载" : "Reload") { load() }.disabled(monitor.busy)
        Button(zh ? "同步投稿" : "Sync submissions") { sync() }
          .buttonStyle(.borderedProminent).disabled(monitor.busy || monitor.clearing)
      }.padding(12)
      ZStack {
        Divider()
        if let progress, !failed {
          ProgressView(value: progress).progressViewStyle(.linear).controlSize(.small)
        }
      }.frame(height: 3)
      OfficialWebsite(site: site).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .tint(Palette.accent)
    .onAppear {
      site.onOriginChange = { origin = $0 }
      site.onSignedIn = { sync() }
      site.onLoadFailure = { failed = true; progress = nil }
      site.onProgress = { value in
        progress = value
        if value == 0 { failed = false; tried = false; connected = false }
      }
      if (url == nil || url == IEEEPortal.dashboard) && site.resumeIEEEChallenge() { return }
      load()
    }
  }

  private func load() {
    failed = false
    tried = false
    if let url { site.web.load(URLRequest(url: url)) }
    else { site.login(verify: monitor.issue == .verify) }
  }

  private func sync() {
    guard !monitor.busy else { return }
    tried = true
    failed = false
    Task { @MainActor in
      connected = await store.refreshSubmissions(for: monitor, force: true)
      tried = true
      if connected, url == nil, site.web.window?.isVisible == true {
        ReviewSiteWindow.forPlatform(monitor.platform).close(for: monitor)
        store.selectedPlatform = monitor.platform
        store.section = ReviewBoard.section
        EditorPresenter.shared.management(store: store)
      }
    }
  }
}

private struct ReplyDeadlineEditor: View {
  let store: ReminderStore
  let paper: ReviewPaper
  let close: () -> Void
  @State private var kind: ReviewActivity
  @State private var deadline: Date
  @State private var start: Date
  @State private var days = 14
  @State private var relative = false
  @State private var error = false
  private var zh: Bool { store.lang.isChinese }

  init(store: ReminderStore, paper: ReviewPaper, close: @escaping () -> Void) {
    self.store = store
    self.paper = paper
    self.close = close
    let due = paper.deadline(at: Date())
    let suggested: ReviewActivity = paper.ieeeOutcome != nil ? .finalCopy : (paper.journal ? .revision : .rebuttal)
    _kind = State(initialValue: due?.kind ?? suggested)
    _deadline = State(initialValue: due?.date ?? Date().addingTimeInterval(7 * 86400))
    _start = State(initialValue: due?.start ?? Date())
    _days = State(initialValue: due?.allottedDays(in: store.displayTimeZone) ?? 14)
  }

  private var resolved: Date {
    if !relative { return deadline }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = store.displayTimeZone
    return calendar.date(byAdding: .day, value: days, to: start) ?? start
  }

  var body: some View {
    VStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 5) {
        Text(paper.shortName).font(.headline)
        Text(paper.title).font(.callout).foregroundStyle(.secondary).lineLimit(2)
      }.frame(maxWidth: .infinity, alignment: .leading)
      Picker(zh ? "任务" : "Task", selection: $kind) {
        ForEach([ReviewActivity.rebuttal, .revision, .finalCopy], id: \.self) {
          Text($0.label(store.lang)).tag($0)
        }
      }.pickerStyle(.segmented)
      Picker(zh ? "设置方式" : "Set by", selection: $relative) {
        Text(zh ? "指定日期" : "Exact date").tag(false)
        Text(zh ? "按邮件天数" : "Days granted").tag(true)
      }.pickerStyle(.segmented)
      VStack(alignment: .leading, spacing: 9) {
        if relative {
          DatePicker(zh ? "起算时间" : "Start", selection: $start, displayedComponents: [.date, .hourAndMinute])
          HStack {
            Text(zh ? "回复期限" : "Days")
            TextField("", value: $days, format: .number).frame(width: 54)
            Stepper(zh ? "天" : "days", value: $days, in: 1...730)
          }
        } else {
          DatePicker(zh ? "截止时间" : "Deadline", selection: $deadline, displayedComponents: [.date, .hourAndMinute])
        }
        let formatted = Shixu.dateText(resolved, "yyyy.MM.dd HH:mm", timeZone: store.displayTimeZone)
        let zone = store.tzPref.footerLabel(in: store.lang)
        Text(zh ? "\(zone) · \(formatted) 截止" : "Due \(formatted) · \(zone)")
          .font(.system(size: 12, weight: .medium)).monospacedDigit()
          .foregroundStyle(valid ? Palette.accent : Palette.danger)
        Text(zh ? "请按邮件确认时区与时间。提前 7 天、1 天和 1 小时提醒。" :
          "Verify the time zone. Alerts at 7 days, 1 day and 1 hour.")
          .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      .environment(\.timeZone, store.displayTimeZone)
      .frame(maxWidth: .infinity, alignment: .leading).padding(12).cardSurface()
      if error { Text(zh ? "未能保存，请重新打开稿件。" : "Couldn't save. Reopen this paper.").foregroundStyle(Palette.danger) }
      Spacer(minLength: 0)
      HStack {
        if paper.manual != nil || !paper.completed.isEmpty {
          Button(zh ? "恢复官网期限" : "Use site dates") { save(nil) }
        }
        Spacer()
        Button(zh ? "取消" : "Cancel") { close() }.keyboardShortcut(.cancelAction)
        Button(zh ? "保存" : "Save") {
          guard valid else { return }
          let due = Subscription.normalizedToMinute(resolved, in: store.displayTimeZone)
          save(ReplyDeadline(kind: kind, date: due, start: relative ? start : nil))
        }.keyboardShortcut(.defaultAction).disabled(!valid)
      }
    }
    .padding(18).tint(Palette.accent).frame(width: 422, height: 388)
  }

  private var valid: Bool {
    (!relative || (1...730).contains(days)) && Subscription.normalizedToMinute(resolved, in: store.displayTimeZone) > Date()
  }

  private func save(_ deadline: ReplyDeadline?) {
    if store.monitor(for: paper.platform).edit(paper.route, change: { item in
      item.manual = deadline
      if item.ieeeOutcome != nil { item.manual?.setAfterAcceptance = true }
      if deadline == nil { item.completed.removeAll() }
    }) {
      store.onChange?()
      Task { await store.refreshNotifications() }
      close()
    } else { error = true }
  }
}
