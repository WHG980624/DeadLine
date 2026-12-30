import SwiftUI
import WebKit

struct ReviewPanel: View {
  let store: ReminderStore
  @State private var confirmRemoval = false
  @State private var showHistory = false
  @State private var showDirectory = false
  @State private var removing: ReviewPlatform?
  private var provider: ReviewPlatform { monitor.platform }
  private var bar: SubmissionBar { store.submissionBar }
  private var choosing: Bool { showDirectory || bar.order.isEmpty }
  private var connectLabel: String {
    provider == .elsevier ? t("查询稿件", "Look up manuscript") : t("登录 \(name)", "Sign in to \(name)")
  }
  private var introduction: String {
    if provider.experimental { return provider.instructions(zh: zh) }
    if ieee { return t("登录 IEEE Publishing Portal，查看稿件状态。\n有审稿决定或返修要求时提醒你。", "Sign in to IEEE Publishing Portal for status changes, decisions and revision alerts.") }
    return t("在官网登录，自动导入你的稿件。\n有新评审、讨论回复或决定时提醒你。",
             "Sign in on OpenReview to import your papers and get alerts for reviews, replies and decisions.")
  }
  private var monitor: ReviewMonitor { store.submissions }
  private var board: ReviewBoard { monitor.board }
  private var ieee: Bool { monitor.platform == .ieee }
  private var name: String { monitor.platform.rawValue }
  private var zh: Bool { store.lang.isChinese }
  private func t(_ zh: String, _ en: String) -> String { store.lang.isChinese ? zh : en }
  private var accountLabel: String {
    if provider.experimental { return t("试用", "Beta") }
    if ieee { return t("期刊投稿", "Journals") }
    guard let id = board.account else { return "" }
    return id.dropFirst().replacingOccurrences(of: "_", with: " ")
  }

  private func ordered(_ papers: [ReviewPaper]) -> [ReviewPaper] {
    papers.sorted { a,b in
      if a.route == monitor.focus { return b.route != monitor.focus }
      if b.route == monitor.focus { return false }
      if (a.unread == nil) != (b.unread == nil) { return a.unread != nil }
      let left = a.deadline(at: store.now)?.date ?? .distantFuture
      let right = b.deadline(at: store.now)?.date ?? .distantFuture
      if left != right { return left < right }
      return (a.entries.last?.date ?? .distantPast) > (b.entries.last?.date ?? .distantPast)
    }
  }

  @ViewBuilder private func badge(_ services: [ReviewPlatform]) -> some View {
    let boards = services.map { store.monitor(for: $0).board }
    let needsLogin = boards.contains(where: \.reauthenticate)
    if needsLogin || boards.contains(where: { $0.papers.contains(where: { $0.unread != nil }) }) {
      Circle().fill(needsLogin ? Palette.warning : Palette.accent).frame(width: 6, height: 6)
    }
  }

  private var platforms: some View {
    HStack(spacing: 3) {
      ViewThatFits(in: .horizontal) {
        platformButtons(icons: true)
        platformButtons(icons: false)
      }
      Spacer(minLength: 1)
      if !bar.overflow.isEmpty {
        Menu {
          ForEach(bar.order, id: \.self) { item in
            Button { select(item) } label: {
              Label(item.rawValue, systemImage: provider == item ? "checkmark" : item.symbol)
            }
          }
        } label: {
          HStack(spacing: 3) {
            badge(bar.overflow)
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
          }.frame(minWidth: 23, minHeight: 26).contentShape(Rectangle())
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .help(t("切换已添加的平台", "Switch platforms"))
          .accessibilityLabel(t("切换已添加的平台", "Switch platforms"))
      }
      CircleIconButton(symbol: "plus", title: t("添加或管理投稿平台", "Add or manage platforms")) {
        showDirectory = true
      }
      .tint(Palette.accent)
    }
  }

  private func platformButtons(icons: Bool) -> some View {
    HStack(spacing: 3) {
      ForEach(bar.visible, id: \.self) { platform in
        let selected = provider == platform
        Button { select(platform) } label: {
          HStack(spacing: 4) {
            if icons { Image(systemName: platform.symbol).font(.system(size: 11, weight: .medium)) }
            Text(platform.tabLabel).font(.system(size: 12, weight: selected ? .semibold : .medium))
            badge([platform])
          }
          .padding(.horizontal, 7).frame(height: 26)
          .foregroundStyle(selected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.secondary))
          .background(selected ? Palette.accent.opacity(0.12) : Color.clear, in: Capsule())
          .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
          .accessibilityLabel(platform.rawValue).help(platform.rawValue)
          .contextMenu { platformActions(platform) }
      }
    }.lineLimit(1).fixedSize(horizontal: true, vertical: false)
  }

  private func select(_ platform: ReviewPlatform) {
    if bar.select(platform) { showDirectory = false }
  }

  private func add(_ platform: ReviewPlatform) {
    guard bar.add(platform) else { return }
    showDirectory = false
    store.onChange?()
    let connection = store.monitor(for: platform)
    if connection.board.account != nil {
      store.refreshSubmissionFeeds()
      Task { await store.refreshNotifications() }
    }
  }

  private func unpin(_ platform: ReviewPlatform) {
    let connection = store.monitor(for: platform)
    guard !connection.clearing, !connection.busy, bar.remove(platform) else { return }
    ReviewSiteWindow.forPlatform(platform).close(for: connection)
    connection.focus = nil
    showDirectory = false
    store.onChange?()
    Task { await store.refreshNotifications() }
  }

  @ViewBuilder private func platformActions(_ item: ReviewPlatform) -> some View {
    if bar.order.first != item {
      Button(t("移到最前", "Move to front")) {
        if bar.moveFirst(item) { showDirectory = false }
      }
    }
    Button(t("从投稿栏移除…", "Remove from bar…")) { removing = item }
      .disabled(store.monitor(for: item).busy || store.monitor(for: item).clearing)
  }

  private func directoryRows(_ platforms: [ReviewPlatform], added: Bool) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(platforms, id: \.self) { item in
        let other = store.monitor(for: item)
        HStack(spacing: 6) {
          Button {
            if added { select(item) } else { add(item) }
          } label: {
            HStack(spacing: 10) {
              Image(systemName: item.symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.accent).frame(width: 26, height: 26)
                .background(Palette.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
              VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                  Text(item.rawValue).font(.system(size: 12.5, weight: .semibold))
                  if item.experimental {
                    Text(t("试用", "Beta")).font(.system(size: 10)).foregroundStyle(.secondary)
                  }
                }
                Text(item == .elsevier ? t("按稿号查询", "Track by manuscript number") : item.destination)
                  .font(Palette.RowFont.caption).foregroundStyle(.secondary)
              }
              Spacer(minLength: 0)
              if added {
                badge([item])
                if other.board.reauthenticate {
                  Text(t("需验证", "Verify")).foregroundStyle(Palette.warning)
                } else if other.board.account != nil {
                  Text(t("已连接", "Connected")).foregroundStyle(Palette.accent)
                }
              } else {
                if other.board.account != nil { Text(t("恢复", "Restore")).foregroundStyle(.secondary) }
                Image(systemName: "plus.circle").font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.accent)
                  .frame(width: 24, height: 25)
              }
            }
            .font(Palette.RowFont.caption).padding(.vertical, 7).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityLabel((added ? t("选择 ", "Select ") : t("添加 ", "Add ")) + item.rawValue)
          if added {
            Menu { platformActions(item) } label: {
              Image(systemName: "ellipsis").frame(width: 24,height: 26).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
              .accessibilityLabel(t("管理 ", "Manage ") + item.rawValue)
          }
        }
        if item != platforms.last { Divider().padding(.leading, 36) }
      }
    }.padding(.horizontal, 12).padding(.vertical, 2).cardSurface()
  }

  private var directory: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 5) {
        Text(bar.available.isEmpty ? t("管理投稿平台", "Manage platforms") : t("添加投稿平台", "Add a platform"))
          .font(.system(size: 14, weight: .semibold))
        Spacer()
        if !bar.order.isEmpty {
          Button(t("完成", "Done")) { showDirectory = false }.buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.accent)
        }
      }.padding(.horizontal, 5)
      if !bar.available.isEmpty {
        Text(t("先添加常用平台，再到官网登录或查稿。", "Add a platform, then sign in or look up a manuscript."))
          .font(Palette.RowFont.caption).foregroundStyle(.secondary).padding(.horizontal, 5)
        directoryRows(bar.available, added: false)
      }
      if !bar.order.isEmpty {
        Text(t("已添加", "Added") + "  \(bar.order.count)").font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(.secondary).padding(.horizontal, 5).padding(.top, 3)
        directoryRows(bar.order, added: true)
      }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if bar.blocked || bar.saveFailed {
        Text(t("投稿栏设置读写失败，原文件已保留。", "Couldn’t save or read the platform list. Original data kept."))
          .font(Palette.RowFont.detail).foregroundStyle(Palette.warning)
      }
      if !choosing { platforms }
      if bar.blocked {
        EmptyView()
      } else if choosing {
        directory
      } else if board.account == nil {
        VStack(spacing: 9) {
          Image(systemName: provider == .openReview ? "doc.text.magnifyingglass" : provider.symbol)
            .font(.system(size: 27, weight: .medium))
            .foregroundStyle(Palette.accent).padding(.bottom, 3)
          Text(provider.experimental ? name : (ieee ? t("跟踪 IEEE 期刊投稿", "Track IEEE manuscripts") : t("跟踪 OpenReview 投稿", "Track OpenReview submissions")))
            .font(.system(size: 15, weight: .semibold))
          Text(introduction)
            .font(.system(size: 12)).foregroundStyle(.secondary)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
          Button { showSite() } label: {
            Label(connectLabel, systemImage: "arrow.up.right.square")
              .font(.system(size: 12.5, weight: .semibold))
              .padding(.horizontal, 9).padding(.vertical, 4)
          }
          .buttonStyle(.borderedProminent).controlSize(.large).padding(.vertical, 4)
          .disabled(monitor.busy || monitor.blocked || monitor.clearing || store.blocked)
          Text(provider == .elsevier
               ? t("试用 · 查询结果链接仅存入本机钥匙串。", "Beta · Your result link stays in this Mac’s Keychain.")
               : t("登录由官网处理，投稿记录仅保存在本机。", "Sign in on the website. Records stay on this Mac."))
            .font(Palette.RowFont.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(20).cardSurface()
        if let issue = monitor.issue { problem(issue) }
      } else {
        accountBar
        if let retry = board.ieeeRetryAt, monitor.issue == .network || monitor.issue == .limited {
          if !monitor.busy {
            let time = Shixu.dateText(retry, "MM.dd HH:mm", timeZone: store.displayTimeZone)
            let hint = retry > store.now
              ? t("同步未完成，将于 \(time) 自动重试", "Sync paused. Retrying at \(time).")
              : t("同步未完成，等待自动重试", "Waiting to retry sync.")
            Label(hint, systemImage: "clock.arrow.circlepath")
              .font(Palette.RowFont.caption).foregroundStyle(.secondary)
              .padding(.horizontal, 6).padding(.vertical, 3)
          }
        } else if let issue = monitor.issue, issue != .partial { problem(issue) }
        if board.papers.isEmpty {
          Text(t("当前账号下没有可见的 \(name) 投稿。", "No \(name) submissions visible for this account."))
            .font(.callout).foregroundStyle(.secondary).padding(.vertical, 14)
            .frame(maxWidth: .infinity).cardSurface()
        } else {
          let groups = Dictionary(grouping: board.papers) { $0.belongsInHistory(at: store.now, focus: monitor.focus) }
          let active = ordered(groups[false] ?? [])
          let history = ordered(groups[true] ?? [])
          ForEach(active) { paper in ReviewCard(store: store, paper: paper) }
          if !history.isEmpty {
            let focused = history.contains { $0.route == monitor.focus }
            let expanded = showHistory || active.isEmpty || focused
            Button {
              if focused { monitor.focus = nil }
              showHistory = !expanded
            } label: {
              HStack {
                Text(t("历史记录", "History"))
                Text("\(history.count)").monospacedDigit()
                if !expanded && history.contains(where: { $0.unread != nil }) {
                  Circle().fill(Palette.accent).frame(width: 6, height: 6)
                    .accessibilityLabel(t("未读更新", "Unread update"))
                }
                Spacer()
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
              }
              .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
              .padding(.horizontal, 6).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(active.isEmpty)
            if expanded {
              ForEach(history) { paper in ReviewCard(store: store, paper: paper) }
            }
          }
        }
        if monitor.issue == .partial {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "info.circle")
            Text(OpenReviewIssue.partial.text(store.lang, platform: provider))
              .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(t("前往官网", "Open site")) { showSite() }.buttonStyle(.link).fixedSize()
          }.font(Palette.RowFont.caption).foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 3)
        }
      }
    }
    .onChange(of: monitor.focus) { if monitor.focus != nil { showDirectory = false } }
    .alert(t("从投稿栏移除 \(removing?.rawValue ?? "")？", "Remove \(removing?.rawValue ?? "") from the bar?"),
           isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { item in
      Button(t("取消", "Cancel"), role: .cancel) {}
      Button(t("移除", "Remove")) { unpin(item) }
    } message: { _ in
      Text(t("暂停该平台的自动检查和提醒。保留登录会话、投稿记录和回复期限，可随时重新添加。",
             "Pauses checks and alerts. Your session, history and deadlines are kept for when you add it again."))
    }
    .alert(t("断开 \(name)？", "Disconnect \(name)?"), isPresented: $confirmRemoval) {
      Button(t("取消", "Cancel"), role: .cancel) {}
      Button(t("断开并清除", "Disconnect & Clear"), role: .destructive) {
        Task {
          ReviewSiteWindow.forPlatform(monitor.platform).close(for: monitor)
          await monitor.disconnect()
          store.onChange?()
        }
      }
    } message: {
      Text(t("将清除本机的登录会话、投稿记录和手动添加的回复期限。官网稿件不受影响。",
             "Removes this Mac's session, submission history and custom deadlines. Papers on the website are unaffected."))
    }
  }

  private func showSite() { EditorPresenter.shared.submissionWebsite(store: store, platform: monitor.platform) }

  private func problem(_ issue: OpenReviewIssue) -> some View {
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.circle")
      Text(issue.text(store.lang, platform: monitor.platform)).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      if [.signIn,.verify,.differentAccount,.authorPage].contains(issue) || (ieee && board.reauthenticate), board.account != nil {
        Button(t("前往官网", "Open site")) { showSite() }.buttonStyle(QuietButton())
      }
    }
    .font(Palette.RowFont.detail).foregroundStyle(Palette.warning)
    .padding(10).background(Palette.warning.opacity(0.09), in: Palette.cardShape)
  }

  private var accountBar: some View {
    HStack(spacing: 9) {
      Image(systemName: "person.crop.circle.fill")
        .font(.system(size: 20)).foregroundStyle(Palette.accent)
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(name).font(.system(size: 12.5, weight: .semibold)).fixedSize()
        Text(accountLabel).font(Palette.RowFont.detail).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer(minLength: 0)
      if provider == .elsevier {
        CircleIconButton(symbol: "doc.badge.plus", title: t("添加稿件", "Add manuscript")) { showSite() }
          .disabled(monitor.busy || monitor.clearing)
      }
      if monitor.busy {
        ProgressView().controlSize(.small).frame(width: 26, height: 26)
          .accessibilityLabel(t("正在同步", "Syncing"))
      } else {
        CircleIconButton(symbol: "arrow.clockwise", title: t("立即同步", "Sync now")) {
          let active = monitor
          Task { await store.refreshSubmissions(for: active, force: true) }
        }.disabled(monitor.clearing)
      }
      Menu {
        Toggle(t("投稿与截止提醒", "Submission and deadline alerts"), isOn: Binding(
          get: { board.alerts }, set: { enabled in
            monitor.setAlerts(enabled)
            Task { await store.refreshNotifications(requestPermission: enabled) }
          }))
        if provider == .elsevier {
          Button(t("添加或重新查询稿件", "Add or look up manuscript")) { showSite() }
        } else {
          Button(provider == .openReview ? t("打开作者任务", "Open author tasks") : t("打开我的稿件", "My submissions")) {
            EditorPresenter.shared.submissionWebsite(store: store, platform: provider, url: provider.portal)
          }
          Button(t("重新登录", "Sign in again")) { showSite() }
        }
        Divider()
        platformActions(provider)
        Divider()
        Button(t("断开连接…", "Disconnect…"), role: .destructive) { confirmRemoval = true }
      } label: {
        Image(systemName: "ellipsis").frame(width: 26, height: 26)
          .background(Palette.controlFill, in: Circle()).contentShape(Circle())
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
      .disabled(monitor.clearing).accessibilityLabel(t("投稿设置", "Submission settings"))
    }.padding(.horizontal, 5).padding(.top, 2)
  }
}

private struct ReviewCard: View {
  let store: ReminderStore
  let paper: ReviewPaper
  @State private var expanded = false
  private var zh: Bool { store.lang.isChinese }
  private var due: ReplyDeadline? { paper.deadline(at: store.now) }
  private var monitor: ReviewMonitor { store.monitor(for: paper.platform) }
  private var focused: Bool { monitor.focus == paper.route }
  private var urgency: Color {
    guard let date = due?.date else { return paper.decision == nil ? Palette.accent : .secondary }
    return date.timeIntervalSince(store.now) < 86400 ? Palette.critical : Palette.warning
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button {
        if focused { monitor.focus = nil; expanded = false }
        else if paper.unread != nil {
          monitor.focus = paper.route
          monitor.markRead(paper.route)
        } else { expanded.toggle() }
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 6) {
            if paper.unread != nil {
              Circle().fill(Palette.accent).frame(width: 7, height: 7)
                .accessibilityLabel(zh ? "未读更新" : "Unread update")
            }
            Text(paper.shortName).font(Palette.RowFont.title)
              .lineLimit(paper.journal ? ((expanded || focused) ? nil : 2) : 1)
              .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            PlanBadge(text: paper.status(at: store.now, lang: store.lang), tint: urgency).layoutPriority(1)
            Image(systemName: (focused || expanded) ? "chevron.up" : "chevron.down")
              .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
          }
          Text(paper.title).font(.system(size: 12)).lineLimit(expanded || focused ? nil : 2)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
          HStack(spacing: 5) {
            if !paper.current {
              Text(zh ? "官网暂未返回 · 上次记录" : "Not returned · Last known state")
            } else if let code = paper.manuscriptID {
              Text(paper.platform == .cmt ? "#" + code : code).monospacedDigit().lineLimit(1).truncationMode(.middle)
            } else if paper.journal {
              Text(zh ? "暂无稿号" : "ID pending")
            } else if !paper.reviews.isEmpty {
              Text(zh ? "评审 \(paper.reviews.count) 份" : "Reviews · \(paper.reviews.count)")
              let scores = paper.reviews.map(\.detail).filter { !$0.isEmpty }
              if !scores.isEmpty {
                Text("·")
                Text(scores.joined(separator: " / ")).monospacedDigit().fontWeight(.medium).lineLimit(1)
              }
            } else {
              Text(zh ? "尚无可见评审" : "No reviews visible yet")
            }
            Spacer(minLength: 0)
            if let status = paper.journalStatus {
              Text(status).lineLimit(1).foregroundStyle(urgency)
            } else if let last = paper.entries.last, let date = last.date {
              Text(Shixu.dateText(date, "MM.dd", timeZone: store.displayTimeZone) + " · " + last.kind.label(store.lang))
                .lineLimit(1)
            }
          }.font(Palette.RowFont.detail).foregroundStyle(.secondary)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if let progress = paper.reviewProgress {
        let invited = progress.invited ?? "—", accepted = progress.accepted ?? "—", completed = progress.completed ?? "—"
        Text(zh ? "已邀请 \(invited)  ·  已接受 \(accepted)  ·  已完成 \(completed)" : "Invited \(invited)  ·  Agreed \(accepted)  ·  Completed \(completed)")
          .font(Palette.RowFont.detail).monospacedDigit().foregroundStyle(.secondary)
      }
      if let due {
        HStack(spacing: 5) {
          Image(systemName: "clock")
          Text(due.kind.label(store.lang) + (zh ? "截止 " : " due ") +
               Shixu.dateText(due.date, "MM.dd HH:mm", timeZone: store.displayTimeZone))
          Spacer(minLength: 0)
          let remaining = due.date.timeIntervalSince(store.now)
          if remaining > 0 {
            let left = ReminderPlanner.subscriptionRemainingText(remaining, lang: store.lang)
            Text(zh ? "还剩 \(left)" : "\(left) left").fontWeight(.semibold)
          }
        }
        .lineLimit(1).minimumScaleFactor(0.85).monospacedDigit().font(Palette.RowFont.detail)
        .foregroundStyle(urgency).padding(8)
        .background(urgency.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
      }
      if let text = paper.pendingNotice, paper.manualDeadline(at: store.now) == nil {
        Text(zh ? "官网期限 · \(text)  请按邮件补全时间" : "Due · \(text)  Confirm the time in your email")
          .font(Palette.RowFont.detail).foregroundStyle(Palette.warning)
          .fixedSize(horizontal: false, vertical: true)
      }
      if expanded || focused { details }
    }.padding(12).cardSurface()
  }

  private var details: some View {
    VStack(alignment: .leading, spacing: 8) {
      Divider()
      if let due {
        let source = paper.manualDeadline(at: store.now) == nil ? paper.platform.rawValue : (zh ? "手动设置" : "Manual")
        HStack {
          Text(source)
          if let days = due.allottedDays(in: store.displayTimeZone) {
            Text(zh ? "· 共 \(days) 天" : "· \(days) days total")
          }
          Spacer()
          Button(zh ? "标记已完成" : "Mark done") {
            monitor.edit(paper.route) { draft in
              let key = draft.manualDeadline(at: store.now) == nil ? due.key : draft.tasks.first(where: { $0.kind == due.kind })?.key
              if let key { draft.completed.insert(key) }
              if draft.ieeeOutcome != nil, let text = draft.dueNotice { draft.completed.insert("final-notice." + text) }
              draft.manual = nil
            }
            store.onChange?()
          }.buttonStyle(.link)
        }.foregroundStyle(.secondary)
      } else if paper.pendingNotice == nil {
        Text(zh ? "暂无待办期限，可按通知邮件补录。" : "No pending deadline. You can add one from your email.")
          .foregroundStyle(.secondary)
      }
      Text(paper.journal ? (zh ? "状态记录 · 按发现时间" : "Status history · first seen") : (zh ? "审稿时间线" : "Review history")).fontWeight(.semibold).padding(.top, 2)
      ForEach(paper.entries.reversed()) { entry in
        HStack(alignment: .firstTextBaseline, spacing: 7) {
          Circle().fill(entry.id == paper.entries.last?.id ? Palette.accent : Color.secondary.opacity(0.4))
            .frame(width: 6, height: 6)
          let originalDate = paper.journal && entry.kind == .submitted
          Text(originalDate ? entry.detail : (entry.date.map { Shixu.dateText($0, "MM.dd HH:mm", timeZone: store.displayTimeZone) } ?? "—"))
            .foregroundStyle(.secondary).monospacedDigit()
          Text(entry.kind.label(store.lang))
          if !originalDate && !entry.detail.isEmpty { Text(entry.detail).fontWeight(.medium).foregroundStyle(Palette.accent) }
        }.textSelection(.enabled)
      }
      HStack {
        Button(paper.journal ? (zh ? "我的稿件" : "My Manuscripts") : (zh ? "查看原帖" : "Open forum")) {
          if paper.platform == .elsevier {
            let result = try? ManuscriptLinks.load(session: monitor.board.session)[paper.route.uuidString]
            EditorPresenter.shared.submissionWebsite(store: store, platform: .elsevier,
                                                      url: result.flatMap(SubmissionPortal.resultURL))
          } else {
            EditorPresenter.shared.submissionWebsite(store: store, platform: paper.platform, url: paper.link)
          }
        }.buttonStyle(QuietButton())
        Spacer()
        Button(zh ? (due == nil ? "添加回复期限" : "修改期限") : (due == nil ? "Add deadline" : "Edit deadline")) {
          EditorPresenter.shared.replyDeadline(store: store, paper: paper)
        }.buttonStyle(QuietButton())
      }.padding(.top, 3)
    }.font(Palette.RowFont.detail)
  }
}
