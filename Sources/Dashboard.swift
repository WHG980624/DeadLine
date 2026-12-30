import AppKit
import SwiftUI

enum Palette {
  static func adaptive(light: NSColor, dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    })
  }

  // Native macOS adaptive surfaces + subtle botanical green tint
  static let panelBody = Color(nsColor: .windowBackgroundColor)
  static let cardFill = Color(nsColor: .quaternarySystemFill)
  static let cardHover = adaptive(light: NSColor(white: 0, alpha: 0.04), dark: NSColor(white: 1, alpha: 0.065))
  static let hairline = adaptive(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.08))
  static let meterTrack = adaptive(light: NSColor(white: 0, alpha: 0.09), dark: NSColor(white: 1, alpha: 0.13))
  static let controlFill = adaptive(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.10))
  static let controlHover = adaptive(light: NSColor(white: 0, alpha: 0.10), dark: NSColor(white: 1, alpha: 0.16))
  static let segmentThumb = adaptive(light: .white, dark: NSColor(white: 1, alpha: 0.18))
  static let mistTint = adaptive(
    light: NSColor(red: 0.22, green: 0.56, blue: 0.38, alpha: 0.055),
    dark: NSColor(red: 0.26, green: 0.66, blue: 0.44, alpha: 0.065)
  )

  // Fresh botanical Mac green primary accent (harmonizes with misty-forest wallpaper)
  static let accent = adaptive(
    light: NSColor(red: 0.155, green: 0.545, blue: 0.345, alpha: 1),
    dark: NSColor(red: 0.310, green: 0.800, blue: 0.525, alpha: 1)
  )
  static let accentText = Color.white
  static let warning = adaptive(
    light: NSColor(red: 0.74, green: 0.40, blue: 0.02, alpha: 1),
    dark: .systemOrange
  )
  static let critical = adaptive(
    light: NSColor(red: 0.84, green: 0.12, blue: 0.14, alpha: 1),
    dark: .systemRed
  )
  static let sage = accent
  static let danger = critical

  static let cardCornerRadius: CGFloat = 12
  static var cardShape: RoundedRectangle {
    RoundedRectangle(cornerRadius: cardCornerRadius, style: .continuous)
  }

  // Shared by the conference, subscription, and quota rows.
  enum RowFont {
    static let title = Font.system(size: 13.5, weight: .semibold)
    static let value = Font.system(size: 13, weight: .semibold, design: .rounded)
    static let detail = Font.system(size: 11)
    static let caption = Font.system(size: 10.5)
  }

  enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 6
    static let m: CGFloat = 8
    static let l: CGFloat = 10
    static let xl: CGFloat = 12
    static let xxl: CGFloat = 14
  }

  static func formatAmount(_ value: Decimal) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.numberStyle = .decimal
    f.minimumFractionDigits = 0
    f.maximumFractionDigits = 2
    return f.string(from: NSDecimalNumber(decimal: value)) ?? NSDecimalNumber(decimal: value).stringValue
  }
}

struct PanelMaterial: NSViewRepresentable {
  var material: NSVisualEffectView.Material = .popover
  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = material
    view.blendingMode = .behindWindow
    view.state = .active
    return view
  }
  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct PanelSurface: View {
  var body: some View {
    ZStack {
      PanelMaterial(material: .popover)
      LinearGradient(
        colors: [Palette.mistTint, Color.clear],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
    }
    .allowsHitTesting(false)
  }
}

struct CardSurfaceModifier: ViewModifier {
  func body(content: Content) -> some View {
    content.background {
      Palette.cardShape
        .fill(Palette.cardFill)
        .overlay {
          Palette.cardShape.strokeBorder(Palette.hairline, lineWidth: 0.5)
        }
    }
  }
}

extension View {
  func cardSurface() -> some View {
    modifier(CardSurfaceModifier())
  }
}

// MARK: - CapsuleSegments

struct CapsuleSegments: View {
  let options: [(value: Int, title: String, count: Int)]
  @Binding var selection: Int
  var height: CGFloat = 28
  @Namespace private var thumb

  var body: some View {
    HStack(spacing: 0) {
      ForEach(options, id: \.value) { option in
        let isSelected = selection == option.value
        Button {
          withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
            selection = option.value
          }
        } label: {
          ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
              Text(option.title)
              if option.count > 0 {
                Text("\(option.count)")
                  .font(.system(size: 10.5, weight: .medium, design: .rounded))
                  .monospacedDigit()
                  .foregroundStyle(isSelected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.tertiary))
              }
            }
            .fixedSize()
            Text(option.title) // Keep the full tab name if its count won't fit.
          }
          .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
          .minimumScaleFactor(0.82)
          .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
          .lineLimit(1)
          .padding(.horizontal, 4)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background {
            if isSelected {
              Capsule()
                .fill(Palette.segmentThumb)
                .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                .overlay { Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5) }
                .matchedGeometryEffect(id: "segmentThumb", in: thumb)
            }
          }
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityValue(option.count > 0 ? String(option.count) : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .padding(2)
    .frame(height: height)
    .background(Palette.controlFill, in: Capsule())
  }
}

// MARK: - Circular Footer Icon Button & Compact Badges

struct CircleIconButton: View {
  let symbol: String
  let title: String
  var selected = false
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(selected ? AnyShapeStyle(Palette.accentText) : (hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)))
        .frame(width: 26, height: 26)
        .background(
          selected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(hovering ? Palette.controlHover : Palette.controlFill),
          in: Circle()
        )
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .help(title)
    .accessibilityLabel(title)
    .onHover { hovering = $0 }
  }
}

struct PlanBadge: View {
  let text: String
  var tint: Color? = nil

  var body: some View {
    Text(text)
      .font(.system(size: 10, weight: .medium))
      .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
      .lineLimit(1)
      .padding(.horizontal, 5.5)
      .padding(.vertical, 2)
      .background(
        tint.map { $0.opacity(0.14) } ?? Palette.controlFill,
        in: RoundedRectangle(cornerRadius: 4.5, style: .continuous)
      )
  }
}

struct LevelBar: View {
  let fill: Double
  let tint: Color

  var body: some View {
    GeometryReader { proxy in
      let clamped = min(max(fill, 0), 1)
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Palette.meterTrack)
        if clamped > 0 {
          Capsule()
            .fill(tint)
            .frame(width: max(5, (proxy.size.width * clamped).rounded()))
        }
      }
    }
    .frame(height: 5)
    .accessibilityHidden(true)
  }
}

struct QuietButton: ButtonStyle {
  var destructive = false
  func makeBody(configuration: Configuration) -> some View {
    QuietButtonBody(configuration: configuration, destructive: destructive)
  }
}

private struct QuietButtonBody: View {
  let configuration: ButtonStyleConfiguration
  let destructive: Bool
  @State private var hovering = false
  var body: some View {
    configuration.label
      .font(.system(size: 11.5, weight: .medium))
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .foregroundStyle(destructive ? AnyShapeStyle(Palette.danger) : AnyShapeStyle(.primary))
      .background(
        destructive
          ? Palette.danger.opacity(configuration.isPressed ? 0.22 : (hovering ? 0.16 : 0.10))
          : (configuration.isPressed || hovering ? Palette.controlHover : Palette.controlFill),
        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 7, style: .continuous)
          .strokeBorder(Palette.hairline, lineWidth: 0.5)
      )
      .onHover { hovering = $0 }
  }
}

// MARK: - RootView (Native Popover Layout)

struct RootView: View {
  @Bindable var store: ReminderStore
  var compact = true
  @State private var measuredHeight: CGFloat = 340
  @State private var lastTab = 0
  @State private var directoryFromSettings = false
  @State private var confirmUpdate = false
  @State private var editingQuotaFeeds = false
  @State private var showConferenceSearch = false
  @State private var conferenceQuery = ""
  @FocusState private var searchFocused: Bool

  private var isTab: Bool {
    store.section == 0 || store.section == 1 || store.section == QuotaTracking.section || store.section == ReviewBoard.section
  }

  private var tabAlertsOff: Bool {
    (store.section == QuotaTracking.section && store.data.quotaNotificationsEnabled == false) ||
    (store.section == ReviewBoard.section && store.submissionBar.selected != nil && !store.submissions.board.alerts)
  }

  private var reminderStatus: String {
    if tabAlertsOff && store.section == ReviewBoard.section {
      return L10n.text("投稿提醒已关闭", "Submission alerts off", lang: store.lang)
    }
    if tabAlertsOff { return L10n.text("重置提醒已关闭", "Reset alerts off", lang: store.lang) }
    return store.notificationAllowed
      ? L10n.text("提醒已开启", "Reminders On", lang: store.lang)
      : L10n.text("检查通知权限", "Check Notifications", lang: store.lang)
  }

  private var upcomingConferenceCount: Int {
    Shixu.conferenceTimeline(store.data.catalog, now: store.now).filter { $0.group == .upcoming }.count
  }

  private var activeSubscriptionCount: Int {
    store.data.subscriptions.filter { $0.status == "active" }.count
  }

  var body: some View {
    VStack(spacing: 0) {
      // Top Bar
      topBar
        .padding(.horizontal, Palette.Spacing.xl)
        .padding(.top, compact ? Palette.Spacing.xl : 30)
        .padding(.bottom, 7)

      // Error Banner
      if let error = store.error {
        HStack(alignment: .top, spacing: 7) {
          Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 11))
            .foregroundStyle(Palette.warning)
            .padding(.top, 1)
          Text(error)
            .font(.system(size: 11.5))
            .foregroundStyle(.primary)
            .fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 4)
          Button { store.error = nil } label: {
            Image(systemName: "xmark")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(.secondary)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(L10n.text("关闭错误提示", "Dismiss error", lang: store.lang))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Palette.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(.horizontal, Palette.Spacing.xl)
        .padding(.bottom, 8)
      }

      // Scrollable Dashboard / Settings / Directory Body
      if store.section == 3 {
        ConferenceCatalogView(store: store)
          .frame(height: compact ? 332 : 500)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: Palette.Spacing.xxl) {
            if store.section == 0 {
              conferences
            } else if store.section == 1 {
              subscriptions
            } else if store.section == QuotaTracking.section {
              if editingQuotaFeeds {
                QuotaPlatformPicker(store: store) { editingQuotaFeeds = false }
              } else if store.data.selectedQuotaFeeds.isEmpty {
                EmptySectionCard(
                  icon: "arrow.triangle.2.circlepath",
                  title: L10n.text("还没有关注的平台", "No Platforms Yet", lang: store.lang),
                  subtitle: L10n.text("点击右下角 + 选择要关注的平台", "Click + below to choose a platform", lang: store.lang)
                )
              } else {
                QuotaPanel(store: store)
              }
            } else if store.section == ReviewBoard.section {
              ReviewPanel(store: store).id(store.submissionBar.selected)
            } else {
              settings
            }
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 6)
          .frame(maxWidth: .infinity, alignment: .leading)
          .onGeometryChange(for: CGFloat.self) { p in p.size.height } action: { height in
            if height > 0, abs(measuredHeight - height) > 0.5 {
              measuredHeight = height
            }
          }
        }
        .scrollIndicators(.hidden)
        .frame(height: min(max(measuredHeight, 100), compact ? 440 : 520))
      }

      // Footer
      VStack(spacing: 0) {
        Divider().opacity(0.6)
        HStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 1.5) {
            HStack(spacing: 5) {
              Text("DeadLine")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.88))
              Text(
                Shixu.dateText(
                  store.now,
                  store.lang.isChinese ? "M月d日 EEEE" : "MMM d, EEE",
                  timeZone: store.displayTimeZone,
                  locale: store.displayLocale
                )
              )
              .font(.system(size: 10.5))
              .foregroundStyle(.secondary)
            }
            HStack(spacing: 5) {
              Circle()
                .fill(tabAlertsOff ? Color.secondary : (store.notificationAllowed ? Palette.accent : Palette.warning))
                .frame(width: 5.5, height: 5.5)
              Text(reminderStatus + " · " + store.tzPref.footerLabel(in: store.lang))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .help(tabAlertsOff ? reminderStatus : store.notificationText)
            }
          }
          .layoutPriority(1)

          Spacer(minLength: 0)

          HStack(spacing: 6) {
            if store.section == QuotaTracking.section && !editingQuotaFeeds {
              let empty = store.data.selectedQuotaFeeds.isEmpty
              if !empty { QuotaRefreshControl(store: store) }
              CircleIconButton(
                symbol: "plus",
                title: empty
                  ? L10n.text("添加平台", "Add platforms", lang: store.lang)
                  : L10n.text("添加或管理额度平台", "Add or manage quota platforms", lang: store.lang)
              ) {
                editingQuotaFeeds = true
              }
              .disabled(store.blocked)
            }
            if store.section == 0 {
              CircleIconButton(
                symbol: "magnifyingglass",
                title: L10n.text("搜索会议 (⌘F)", "Search conferences (⌘F)", lang: store.lang),
                selected: showConferenceSearch || !conferenceQuery.isEmpty
              ) {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                  if showConferenceSearch {
                    showConferenceSearch = false
                    conferenceQuery = ""
                    searchFocused = false
                  } else {
                    showConferenceSearch = true
                    searchFocused = true
                  }
                }
              }
              .keyboardShortcut("f", modifiers: .command)
            }
            if store.section == 0 || store.section == 1 {
              CircleIconButton(
                symbol: "plus",
                title: store.section == 0
                  ? L10n.text("筛选并添加会议", "Browse & add conferences", lang: store.lang)
                  : L10n.text("添加订阅", "Add subscription", lang: store.lang)
              ) {
                if store.section == 0 {
                  withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                    directoryFromSettings = false
                    store.section = 3
                  }
                } else {
                  EditorPresenter.shared.subscription(store: store, item: nil)
                }
              }
            }
            CircleIconButton(
              symbol: "gearshape",
              title: store.section == 2
                ? L10n.text("返回提醒", "Back", lang: store.lang)
                : L10n.text("提醒设置", "Settings", lang: store.lang),
              selected: store.section == 2
            ) {
              withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                store.section = store.section == 2 ? lastTab : 2
              }
            }
            if !compact {
              CircleIconButton(
                symbol: "arrow.up.right",
                title: L10n.text("收起到菜单栏", "Collapse to menu bar", lang: store.lang)
              ) {
                EditorPresenter.shared.managementWindow?.close()
                EditorPresenter.shared.showPopover?()
              }
            }
          }
        }
        .padding(.horizontal, Palette.Spacing.xl)
        .padding(.vertical, 10)
      }
    }
    .frame(width: compact ? 360 : nil)
    .fixedSize(horizontal: false, vertical: true)
    .background(PanelSurface())
    .tint(Palette.accent)
    .onChange(of: store.section, initial: true) {
      if isTab { lastTab = store.section }
      if store.section != QuotaTracking.section { editingQuotaFeeds = false }
    }
    .onGeometryChange(for: CGFloat.self) { p in p.size.height } action: { height in
      if compact, height > 0 {
        EditorPresenter.shared.resizePopover?(NSSize(width: 360, height: height))
      } else if height > 0 {
        EditorPresenter.shared.resizeManagement(height: height)
      }
    }
  }

  @ViewBuilder
  private var topBar: some View {
    if isTab {
      CapsuleSegments(
        options: [
          (0, L10n.text("会议", "Conferences", lang: store.lang), upcomingConferenceCount),
          (ReviewBoard.section, L10n.text("投稿进度", "Papers", lang: store.lang), store.reviewMonitors.reduce(0) { $0 + $1.board.papers.count }),
          (1, L10n.text("订阅", "Subscriptions", lang: store.lang), activeSubscriptionCount),
          (QuotaTracking.section, L10n.text("额度重置", "Resets", lang: store.lang), 0)
        ],
        selection: $store.section
      )
    } else if store.section == 3 {
      ZStack {
        Text(L10n.text("会议目录", "Directory", lang: store.lang))
          .font(.system(size: 13.5, weight: .semibold))
        HStack {
          Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
              store.section = directoryFromSettings ? 2 : 0
            }
          } label: {
            Image(systemName: "chevron.backward")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Palette.accent)
              .frame(width: 28, height: 28)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .help(L10n.text("返回", "Back", lang: store.lang))
          .accessibilityLabel(L10n.text("返回", "Back", lang: store.lang))
          Spacer()
          Button {
            EditorPresenter.shared.conference(store: store, item: nil)
          } label: {
            HStack(spacing: 3) {
              Image(systemName: "square.and.pencil")
                .font(.system(size: 10, weight: .semibold))
              Text(L10n.text("手动新建", "Custom", lang: store.lang))
                .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Palette.accent.opacity(0.12), in: Capsule())
          }
          .buttonStyle(.plain)
          .help(L10n.text("手动添加 CCFDDL 未收录的会议", "Add a conference manually", lang: store.lang))
        }
      }
      .frame(height: 28)
    } else {
      ZStack {
        Text(L10n.text("设置", "Settings", lang: store.lang))
          .font(.system(size: 13.5, weight: .semibold))
        HStack {
          Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
              store.section = lastTab
            }
          } label: {
            Image(systemName: "chevron.backward")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Palette.accent)
              .frame(width: 28, height: 28)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .help(L10n.text("返回", "Back", lang: store.lang))
          .accessibilityLabel(L10n.text("返回", "Back", lang: store.lang))
          Spacer()
        }
      }
      .frame(height: 28)
    }
  }

  // MARK: - Conferences Tab

  @ViewBuilder var conferences: some View {
    let timeline = Shixu.conferenceTimeline(store.data.catalog, now: store.now)
    let q = conferenceQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let filteredTimeline: [Shixu.ConferenceTiming] = {
      guard !q.isEmpty else { return timeline }
      return timeline.filter { entry in
        let conf = entry.conference
        return conf.name.lowercased().contains(q)
          || String(conf.year).contains(q)
          || conf.field.lowercased().contains(q)
          || L10n.fieldTitle(conf.field, lang: store.lang).lowercased().contains(q)
          || (conf.track ?? "").lowercased().contains(q)
          || conf.meeting.lowercased().contains(q)
          || conf.note.lowercased().contains(q)
      }
    }()

    if timeline.isEmpty {
      EmptySectionCard(
        icon: "calendar.badge.plus",
        title: L10n.text("还没有会议", "No Conferences Yet", lang: store.lang),
        subtitle: L10n.text("点击右下角 + 从 CCFDDL 目录筛选或手动添加", "Click + below to browse CCFDDL or add manually", lang: store.lang)
      )
    } else {
      if showConferenceSearch || !conferenceQuery.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
          TextField(
            L10n.text("筛选已关注会议、领域或轮次…", "Filter conferences, fields, tracks…", lang: store.lang),
            text: $conferenceQuery
          )
          .textFieldStyle(.plain)
          .font(.system(size: 12))
          .focused($searchFocused)
          .onKeyPress(.escape) {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
              conferenceQuery = ""
              showConferenceSearch = false
              searchFocused = false
            }
            return .handled
          }
          if !conferenceQuery.isEmpty {
            Button { conferenceQuery = "" } label: {
              Image(systemName: "xmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("清除筛选", "Clear filter", lang: store.lang))
          }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Palette.controlFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Palette.hairline, lineWidth: 0.5)
        )
      }

      if filteredTimeline.isEmpty {
        EmptySectionCard(
          icon: "magnifyingglass",
          title: L10n.text("没有匹配的会议", "No Matching Conferences", lang: store.lang),
          subtitle: L10n.text("试试修改关键词或清除筛选条件", "Try another keyword or clear the filter", lang: store.lang)
        )
      } else {
        ForEach(Shixu.TimingGroup.allCases, id: \.rawValue) { group in
          let items = filteredTimeline.filter { $0.group == group }
          if !items.isEmpty {
            ConferenceSection(store: store, group: group, items: items, forceExpand: !q.isEmpty)
          }
        }
      }
    }
  }

  // MARK: - Subscriptions Tab

  @ViewBuilder var subscriptions: some View {
    if store.data.subscriptions.isEmpty {
      EmptySectionCard(
        icon: "creditcard",
        title: L10n.text("还没有订阅", "No Subscriptions Yet", lang: store.lang),
        subtitle: L10n.text("点击右下角 + 添加订阅到期提醒", "Click + below to track a renewal", lang: store.lang)
      )
    } else {
      SubscriptionSummarySection(store: store)

      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        HStack {
          Text(L10n.text("订阅项目", "Subscriptions", lang: store.lang))
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
          Spacer()
          Text(L10n.text("\(store.data.subscriptions.count) 项", "\(store.data.subscriptions.count)", lang: store.lang))
            .font(.system(size: 11))
            .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Palette.Spacing.xl)

        let sorted = store.data.subscriptions.sorted {
          if ($0.status == "active") != ($1.status == "active") { return $0.status == "active" }
          return $0.nextRenewal < $1.nextRenewal
        }
        VStack(spacing: 0) {
          ForEach(Array(sorted.enumerated()), id: \.element.id) { index, item in
            SubscriptionRow(store: store, item: item)
            if index < sorted.count - 1 {
              Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)
            }
          }
        }
        .cardSurface()
      }
    }
  }

  // MARK: - Settings Screen (macOS Grouped Settings Style)

  var quotaSettings: some View {
    let enabled = store.data.quotaNotificationsEnabled != false
    let title = L10n.text("重置通知", "Reset notifications", lang: store.lang)
    let timing = L10n.text(
      "额外重置公布时及确定时间前 30 分钟提醒",
      "On extra reset announcements and 30 minutes before a confirmed time.",
      lang: store.lang
    )
    return VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
      Text(L10n.text("额度重置提醒", "Quota Reset Reminders", lang: store.lang))
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, Palette.Spacing.xl)

      HStack(spacing: Palette.Spacing.s) {
        Label {
          VStack(alignment: .leading, spacing: 3) {
            Text(title)
            Text(timing)
              .font(.system(size: 11))
              .foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        } icon: {
          Image(systemName: enabled ? "bell.badge" : "bell.slash")
        }
        .font(.system(size: 12.5))
        .accessibilityHidden(true)
        Spacer(minLength: 0)
        Toggle(title, isOn: Binding(
          get: { store.data.quotaNotificationsEnabled != false },
          set: { value in store.update { $0.quotaNotificationsEnabled = value } }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.small)
        .accessibilityHint(timing)
      }
      .padding(.horizontal, Palette.Spacing.xl)
      .padding(.vertical, 9)
      .cardSurface()

      Text(L10n.text("仅追踪公开公告。预测和重置券只展示，不推送。", "Public announcements only. Forecasts and credits don’t trigger alerts.", lang: store.lang))
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Palette.Spacing.xl)

      if store.data.selectedQuotaFeeds.isEmpty {
        Text(L10n.text("在「额度重置」中点 + 添加平台后，可设置自然重置提醒。", "Add a platform under Resets to set a personal reset reminder.", lang: store.lang))
          .font(.system(size: 11)).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, Palette.Spacing.xl)
      } else {
        NaturalResetSettings(store: store)
          .padding(.top, Palette.Spacing.xs)
      }
    }
  }

  var settings: some View {
    VStack(alignment: .leading, spacing: Palette.Spacing.xxl) {
      // Section 0: General Preferences
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text(L10n.text("通用", "General", lang: store.lang))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        VStack(spacing: 0) {
          HStack {
            Label(L10n.text("界面语言", "Language", lang: store.lang), systemImage: "globe")
              .font(.system(size: 12.5))
            Spacer()
            Picker(
              "",
              selection: Binding(
                get: { store.langPref },
                set: { pref in store.update { $0.language = pref } }
              )
            ) {
              ForEach(AppLanguage.allCases) { option in
                Text(option.label(in: store.lang)).tag(option)
              }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 8)

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          HStack {
            Label(L10n.text("显示时区", "Display Time Zone", lang: store.lang), systemImage: "clock")
              .font(.system(size: 12.5))
            Spacer()
            Picker(
              "",
              selection: Binding(
                get: { store.tzPref },
                set: { pref in store.update { $0.timeZonePreference = pref } }
              )
            ) {
              ForEach(TimeZonePreference.allCases) { option in
                Text(option.label(in: store.lang)).tag(option)
              }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 8)

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          HStack {
            Label(L10n.text("开机自动启动", "Launch at Login", lang: store.lang), systemImage: "power.circle")
              .font(.system(size: 12.5))
            Spacer()
            Toggle(
              L10n.text("开机自动启动", "Launch at Login", lang: store.lang),
              isOn: Binding(
                get: { store.launchAtLoginEnabled },
                set: { store.setLaunchAtLogin($0) }
              )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 9)

          if store.launchAtLoginRequiresApproval {
            Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)
            SettingsActionRow(
              title: L10n.text("在系统设置中允许登录项", "Approve Login Item in Settings", lang: store.lang),
              symbol: "exclamationmark.circle",
              trailingText: L10n.text("待批准", "Pending", lang: store.lang),
              trailingTint: Palette.warning
            ) {
              store.openLoginItemsSettings()
            }
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: updateTitle,
            symbol: "arrow.down.circle",
            trailingText: updateTrailingText,
            trailingTint: updateTrailingTint
          ) {
            switch store.updateState {
            case .available(_, let url):
              if store.canInstallUpdate { confirmUpdate = true }
              else { NSWorkspace.shared.open(url) }
            case .installing, .checking: break
            default: Task { await store.checkForUpdates() }
            }
          }
          .alert(L10n.text("更新并重启 DeadLine？", "Update and restart DeadLine?", lang: store.lang),
                 isPresented: $confirmUpdate) {
            Button(L10n.text("取消", "Cancel", lang: store.lang), role: .cancel) {}
            Button(L10n.text("更新并重启", "Update and Restart", lang: store.lang)) {
              Task { await store.installUpdate() }
            }
          } message: {
            if case .available(let tag, _) = store.updateState {
              Text(L10n.text("将从 GitHub Releases 下载 \(tag)，替换当前应用并重启。本机记录会保留。",
                             "Download \(tag) from GitHub Releases, replace the current app and restart. Your local records will be kept.",
                             lang: store.lang))
            }
          }
          if case .available = store.updateState {
            Button(L10n.text("重新检查", "Check Again", lang: store.lang)) {
              Task { await store.checkForUpdates() }
            }.buttonStyle(.link).font(.caption).padding(.bottom, 8)
          } else if case .installFailed(let url) = store.updateState {
            Button(L10n.text("打开 GitHub 发布页 ↗", "Open GitHub release ↗", lang: store.lang)) {
              NSWorkspace.shared.open(url)
            }.buttonStyle(.link).font(.caption).padding(.bottom, 8)
          }
        }
        .cardSurface()
      }

      // Section 1: Conference Reminders
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text(L10n.text("会议提醒", "Conference Reminders", lang: store.lang))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        VStack(spacing: 0) {
          HStack {
            Label(L10n.text("截稿前推送通知", "Deadline Notifications", lang: store.lang), systemImage: "calendar.badge.clock")
              .font(.system(size: 12.5))
            Spacer()
            Toggle(
              L10n.text("会议提醒", "Conference Reminders", lang: store.lang),
              isOn: Binding(
                get: { store.data.conferenceEnabled },
                set: { v in store.update { $0.conferenceEnabled = v } }
              )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 9)

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          HStack {
            Text(L10n.text("摘要与全文提前", "Abstract & Paper", lang: store.lang))
              .font(.system(size: 12.5))
            Spacer()
            HStack(spacing: 5) {
              ForEach(ReminderPlanner.paperDays, id: \.self) { day in
                let selected = store.data.reminderDays.contains(day)
                Button {
                  store.update { d in
                    if selected {
                      d.reminderDays.removeAll { $0 == day }
                    } else {
                      d.reminderDays = Array(Set(d.reminderDays + [day])).sorted(by: >)
                    }
                  }
                } label: {
                  Text(L10n.text("\(day) 天", "\(day)d", lang: store.lang))
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.secondary))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                      selected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(Palette.controlFill),
                      in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text("提前 \(day) 天", "\(day) days before", lang: store.lang))
                .accessibilityAddTraits(selected ? .isSelected : [])
              }
            }
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 9)
          .opacity(store.data.conferenceEnabled ? 1 : 0.45)
          .disabled(!store.data.conferenceEnabled)
        }
        .cardSurface()

        Text(
          L10n.text(
            "首次同步到截稿日期时提醒。摘要/注册与全文按所选天数提前提醒，补充材料提前 1 天；睡眠或锁屏时暂缓，恢复使用后只补发仍有效的提醒。",
            "Notifies once when a new deadline appears. Abstract/registration and full-paper follow the selected lead days; supplement reminds 1 day ahead. Missed alerts while asleep catch up only if still relevant.",
            lang: store.lang
          )
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .padding(.horizontal, Palette.Spacing.xl)
      }

      // Section 2: Subscription Reminders
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text(L10n.text("订阅提醒", "Subscription Reminders", lang: store.lang))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        VStack(spacing: 0) {
          HStack {
            Label(L10n.text("到期前推送通知", "Renewal Notifications", lang: store.lang), systemImage: "creditcard")
              .font(.system(size: 12.5))
            Spacer()
            Toggle(
              L10n.text("订阅提醒", "Subscription Reminders", lang: store.lang),
              isOn: Binding(
                get: { store.data.subscriptionEnabled },
                set: { v in store.update { $0.subscriptionEnabled = v } }
              )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 9)

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          HStack {
            Text(L10n.text("到期前提前", "Lead Times", lang: store.lang))
              .font(.system(size: 12.5))
            Spacer()
            HStack(spacing: 5) {
              ForEach(ReminderPlanner.subscriptionLeadOptions, id: \.self) { mins in
                let activeLeads = store.data.effectiveSubscriptionLeadMinutes
                let selected = activeLeads.contains(mins)
                Button {
                  store.update { d in
                    var current = d.effectiveSubscriptionLeadMinutes
                    if selected {
                      current.removeAll { $0 == mins }
                    } else {
                      current = Array(Set(current + [mins])).sorted(by: >)
                    }
                    d.subscriptionLeadMinutes = current
                  }
                } label: {
                  Text(ReminderPlanner.subscriptionLeadLabel(mins, lang: store.lang))
                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.secondary))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                      selected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(Palette.controlFill),
                      in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                  L10n.text(
                    "提前 \(ReminderPlanner.subscriptionLeadLabel(mins, lang: store.lang))",
                    "\(ReminderPlanner.subscriptionLeadLabel(mins, lang: store.lang)) before",
                    lang: store.lang
                  )
                )
                .accessibilityAddTraits(selected ? .isSelected : [])
              }
            }
          }
          .padding(.horizontal, Palette.Spacing.xl)
          .padding(.vertical, 9)
          .opacity(store.data.subscriptionEnabled ? 1 : 0.45)
          .disabled(!store.data.subscriptionEnabled)
        }
        .cardSurface()

        Text(
          L10n.text(
            "按精确到期时刻提前提醒；睡眠或锁屏时暂缓，恢复使用后只补发最近仍有效的提醒。到达到期时间后在订阅卡片内确认是否续费。",
            "Reminds ahead of the exact due time while awake; missed alerts while asleep catch up only if still relevant. Confirm renewal inside the card once due.",
            lang: store.lang
          )
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        .padding(.horizontal, Palette.Spacing.xl)
      }

      quotaSettings

      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text(L10n.text("会议数据", "Conference Data", lang: store.lang))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        VStack(spacing: 0) {
          SettingsActionRow(
            title: L10n.text("筛选与管理会议", "Browse & Manage Conferences", lang: store.lang),
            symbol: "line.3.horizontal.decrease.circle",
            trailingText: L10n.text("已关注 \(store.trackedSeriesKeys.count) 个", "\(store.trackedSeriesKeys.count) tracked", lang: store.lang)
          ) {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
              directoryFromSettings = true
              store.section = 3
            }
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: L10n.text("立即同步 CCFDDL", "Sync CCFDDL Now", lang: store.lang),
            symbol: "arrow.clockwise",
            trailingText: store.ccfddlStatus
          ) {
            Task { await store.refreshConferenceFeed(force: true) }
          }
          .disabled(store.ccfddlSyncing || store.blocked)
        }
        .cardSurface()

        Text(L10n.text("仅同步已关注的会议 · 已截止会议保留 30 天", "Only tracked conferences are synced · Past deadlines stay for 30 days", lang: store.lang))
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)
      }

      // Section 3: System Actions
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        VStack(spacing: 0) {
          SettingsActionRow(
            title: L10n.text("检查通知权限", "Notification Permission", lang: store.lang),
            symbol: "bell.badge",
            trailingText: store.notificationAllowed
              ? L10n.text("已开启", "Enabled", lang: store.lang)
              : L10n.text("去开启", "Open Settings", lang: store.lang),
            trailingTint: store.notificationAllowed ? Palette.accent : Palette.warning
          ) {
            Task {
              await store.refreshNotifications(requestPermission: true)
              if !store.notificationAllowed {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
              }
            }
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: L10n.text("导出日历 (.ics)…", "Export Calendar (.ics)…", lang: store.lang),
            symbol: "calendar.badge.plus"
          ) {
            EditorPresenter.shared.exportCalendar(store: store)
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: L10n.text("导出备份 (.json)…", "Export Backup (.json)…", lang: store.lang),
            symbol: "square.and.arrow.up"
          ) {
            EditorPresenter.shared.export(store: store)
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: L10n.text("导入备份…", "Import Backup…", lang: store.lang),
            symbol: "square.and.arrow.down"
          ) {
            EditorPresenter.shared.importBackup(store: store)
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: L10n.text("退出 DeadLine", "Quit DeadLine", lang: store.lang),
            symbol: "power",
            destructive: true
          ) {
            NSApp.terminate(nil)
          }
        }
        .cardSurface()

        Text(
          L10n.text(
            "会议日期核验于 \(store.data.catalog.verifiedOn) · v\(store.currentVersion)",
            "Dates verified \(store.data.catalog.verifiedOn) · v\(store.currentVersion)",
            lang: store.lang
          )
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, Palette.Spacing.xl)
      }
    }
  }

  private var updateTitle: String {
    switch store.updateState {
    case .available:
      return store.canInstallUpdate ? L10n.text("更新并重启", "Update and Restart", lang: store.lang)
        : L10n.text("查看发布页", "View Release", lang: store.lang)
    case .installing: return L10n.text("正在更新", "Updating", lang: store.lang)
    default: return L10n.text("检查更新", "Check for Updates", lang: store.lang)
    }
  }

  private var updateTrailingText: String {
    switch store.updateState {
    case .idle: return "v\(store.currentVersion)"
    case .checking: return L10n.text("检查中…", "Checking…", lang: store.lang)
    case .noRelease: return L10n.text("暂无正式版", "No public release", lang: store.lang)
    case .upToDate: return L10n.text("暂无更新 · v\(store.currentVersion)", "Up to date · v\(store.currentVersion)", lang: store.lang)
    case .available(let tag, _): return "v\(store.currentVersion) → \(tag)"
    case .installing(let tag): return L10n.text("下载并校验 \(tag)…", "Downloading and verifying \(tag)…", lang: store.lang)
    case .installFailed: return L10n.text("安装失败，点此重试", "Update failed · Retry", lang: store.lang)
    case .failed: return L10n.text("检查失败，点此重试", "Check failed · Retry", lang: store.lang)
    }
  }

  private var updateTrailingTint: Color {
    switch store.updateState {
    case .available, .installing: return Palette.accent
    case .failed, .installFailed: return Palette.warning
    default: return .secondary
    }
  }
}

private struct SettingsActionRow: View {
  let title: String
  let symbol: String
  var trailingText: String? = nil
  var trailingTint: Color? = nil
  var destructive = false
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: symbol)
          .font(.system(size: 12))
          .foregroundStyle(destructive ? AnyShapeStyle(Palette.danger) : AnyShapeStyle(Palette.accent))
          .frame(width: 16)
        Text(title)
          .font(.system(size: 12.5))
          .foregroundStyle(destructive ? AnyShapeStyle(Palette.danger) : AnyShapeStyle(.primary))
        Spacer()
        if let trailingText {
          Text(trailingText)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(trailingTint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
        }
        if !destructive {
          Image(systemName: "chevron.right")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.tertiary)
        }
      }
      .padding(.horizontal, Palette.Spacing.xl)
      .padding(.vertical, 9)
      .background(hovering ? Palette.cardHover : Color.clear)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
  }
}

private struct EmptySectionCard: View {
  let icon: String
  let title: String
  let subtitle: String
  var body: some View {
    VStack(spacing: 6) {
      Image(systemName: icon)
        .font(.system(size: 20, weight: .light))
        .foregroundStyle(.secondary)
      Text(title)
        .font(.system(size: 13, weight: .medium))
      Text(subtitle)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 24)
    .cardSurface()
  }
}

// MARK: - Conference Section & Rows

struct ConferenceSection: View {
  let store: ReminderStore
  let group: Shixu.TimingGroup
  let items: [Shixu.ConferenceTiming]
  var forceExpand: Bool = false
  @State private var expanded: Bool
  @State private var hoveringHeader = false

  init(store: ReminderStore, group: Shixu.TimingGroup, items: [Shixu.ConferenceTiming], forceExpand: Bool = false) {
    self.store = store
    self.group = group
    self.items = items
    self.forceExpand = forceExpand
    _expanded = State(initialValue: group == .upcoming)
  }

  private var isExpanded: Bool { expanded || forceExpand }

  var title: String {
    group.title(lang: store.lang)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
      Button {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
          expanded.toggle()
        }
      } label: {
        HStack(spacing: 6) {
          Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(group == .upcoming ? AnyShapeStyle(.primary.opacity(0.85)) : AnyShapeStyle(.secondary))
          Text("\(items.count)")
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.tertiary)
          Spacer()
          Image(systemName: "chevron.right")
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(.tertiary)
            .rotationEffect(.degrees(isExpanded ? 90 : 0))
        }
        .padding(.horizontal, Palette.Spacing.xl)
        .padding(.vertical, 3)
        .background(
          hoveringHeader ? Palette.controlFill.opacity(0.6) : Color.clear,
          in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .onHover { hoveringHeader = $0 }
      .accessibilityLabel(
        L10n.text(
          "\(title)，\(isExpanded ? "收起" : "展开")，\(items.count) 场会议",
          "\(title), \(isExpanded ? "collapse" : "expand"), \(items.count) conferences",
          lang: store.lang
        )
      )

      if isExpanded {
        VStack(spacing: 0) {
          ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            ConferenceRow(store: store, item: item)
            if index < items.count - 1 {
              Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)
            }
          }
        }
        .cardSurface()
      }
    }
  }
}

struct ConferenceRow: View {
  @Bindable var store: ReminderStore
  let item: Shixu.ConferenceTiming
  @State private var expanded: Bool
  @State private var hovering = false

  init(store: ReminderStore, item: Shixu.ConferenceTiming, expanded: Bool = false) {
    self.store = store
    self.item = item
    _expanded = State(initialValue: expanded)
  }

  private var severityColor: Color {
    guard item.group == .upcoming, let date = item.date else { return .secondary }
    let diff = date.timeIntervalSince(store.now)
    if diff <= 172800 { return Palette.critical }
    if diff <= 14 * 86400 { return Palette.warning }
    return Palette.accent
  }

  private var proximityFill: Double {
    guard item.group == .upcoming, let date = item.date else { return 0 }
    let remaining = max(0, date.timeIntervalSince(store.now))
    let window: TimeInterval = 60 * 86400
    let ratio = 1.0 - min(remaining / window, 1.0)
    return max(0.08, min(ratio, 0.98))
  }

  private var countdownText: String {
    guard let date = item.date else { return L10n.text("待公布", "TBA", lang: store.lang) }
    if item.group == .upcoming {
      let diff = date.timeIntervalSince(store.now)
      if diff < 172800 && diff > 0 {
        let parts = Shixu.countdown(date, now: store.now, lang: store.lang)
        return parts.1.isEmpty ? parts.0 : "\(parts.0) \(parts.1)"
      }
      return Shixu.compactCountdown(date, now: store.now, lang: store.lang)
    }
    return L10n.text("已截止", "Passed", lang: store.lang)
  }

  private var trackLabel: String {
    (item.conference.track ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var localizedField: String {
    L10n.fieldTitle(item.conference.field, lang: store.lang)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Button {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
          expanded.toggle()
        }
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          // Row 1: Conference name + year + stage/track badge + countdown
          HStack(alignment: .center, spacing: 6) {
            Text(item.conference.name)
              .font(Palette.RowFont.title)
              .foregroundStyle(item.group == .past ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
              .lineLimit(1)
              .layoutPriority(2)

            Text(String(item.conference.year))
              .font(.system(size: 11, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.secondary)
              .fixedSize()

            if let title = item.milestone?.title {
              PlanBadge(text: L10n.milestoneTitle(title, lang: store.lang))
                .fixedSize()
            } else if !localizedField.isEmpty {
              PlanBadge(text: localizedField)
                .fixedSize()
            }

            if !trackLabel.isEmpty {
              PlanBadge(text: trackLabel, tint: Palette.accent)
                .frame(maxWidth: 92, alignment: .leading)
                .help(trackLabel)
            }

            if store.data.muted.contains(item.id) {
              Image(systemName: "bell.slash.fill")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 4)

            if item.date != nil {
              Text(countdownText)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(item.group == .upcoming ? AnyShapeStyle(severityColor) : AnyShapeStyle(.tertiary))
                .fixedSize()
                .layoutPriority(1)
            }

            Image(systemName: "chevron.down")
              .font(.system(size: 9, weight: .semibold))
              .foregroundStyle(.tertiary)
              .rotationEffect(.degrees(expanded ? 180 : 0))
          }

          // Row 2: Progress meter + date (for upcoming) or clean metadata line
          if item.group == .upcoming, let date = item.date {
            HStack(spacing: 10) {
              LevelBar(fill: proximityFill, tint: severityColor)
              Text(Shixu.dateText(date, "MM.dd HH:mm", timeZone: store.displayTimeZone, locale: store.displayLocale))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .fixedSize()
            }
          } else {
            HStack(spacing: 6) {
              if let date = item.date {
                Text(Shixu.dateText(date, "yyyy.MM.dd HH:mm", timeZone: store.displayTimeZone, locale: store.displayLocale))
                  .font(.system(size: 10.5, design: .monospaced))
                  .foregroundStyle(.tertiary)
              } else {
                Text(item.conference.meeting.isEmpty ? L10n.text("投稿日期待公布", "Dates TBA", lang: store.lang) : item.conference.meeting)
                  .font(Palette.RowFont.detail)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              Spacer()
              if !localizedField.isEmpty && item.milestone != nil {
                Text(localizedField)
                  .font(.system(size: 10.5))
                  .foregroundStyle(.tertiary)
              }
            }
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.conference.displayName + (expanded ? L10n.text("，收起", ", collapse", lang: store.lang) : L10n.text("，展开", ", expand", lang: store.lang)))

      if expanded {
        VStack(alignment: .leading, spacing: 8) {
          // Submission stages table
          VStack(alignment: .leading, spacing: 5.5) {
            ForEach(Shixu.stagesForConference(item.conference)) { stage in
              let milestone = stage.milestoneID.flatMap { id in
                item.conference.milestones.first(where: { $0.id == id })
              }
              let stageDate = milestone?.date
              let isPassed = stageDate.map { $0 <= store.now } ?? false
              let isNext = milestone != nil && milestone?.id == item.milestone?.id && item.group == .upcoming

              HStack(spacing: 7) {
                Group {
                  if isPassed {
                    Image(systemName: "checkmark")
                      .font(.system(size: 9, weight: .bold))
                      .foregroundStyle(Palette.accent)
                  } else if isNext {
                    Circle()
                      .fill(severityColor)
                      .frame(width: 6, height: 6)
                  } else {
                    Circle()
                      .strokeBorder(.tertiary, lineWidth: 1.1)
                      .frame(width: 5.5, height: 5.5)
                  }
                }
                .frame(width: 11)

                Text(L10n.stageLabel(stage.id, fallback: stage.label, lang: store.lang))
                  .font(.system(size: 11, weight: isNext ? .medium : .regular))
                  .foregroundStyle(isNext ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))

                Spacer(minLength: 4)

                if let m = milestone, let date = m.date {
                  Text(Shixu.dateText(date, "yyyy.MM.dd HH:mm", timeZone: store.displayTimeZone, locale: store.displayLocale))
                    .font(.system(size: 10.5, weight: isNext ? .medium : .regular, design: .monospaced))
                    .foregroundStyle(isNext ? AnyShapeStyle(severityColor) : AnyShapeStyle(.secondary))
                    .strikethrough(isPassed)
                    .help(m.original)
                } else {
                  Text(L10n.text("待公布", "TBA", lang: store.lang))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .help(L10n.stageNote(stage.note, lang: store.lang))
                }
              }
            }
          }
          .padding(9)
          .background(Palette.controlFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

          if !trackLabel.isEmpty {
            Label(trackLabel, systemImage: "flag")
              .font(.system(size: 11))
              .foregroundStyle(Palette.accent)
              .fixedSize(horizontal: false, vertical: true)
          }

          if !item.conference.meeting.isEmpty {
            Label(item.conference.meeting, systemImage: "mappin.and.ellipse")
              .font(.system(size: 11))
              .foregroundStyle(.secondary)
          }

          if !item.conference.note.isEmpty {
            Text(item.conference.note)
              .font(.system(size: 10.5))
              .foregroundStyle(.secondary)
              .lineSpacing(3)
              .fixedSize(horizontal: false, vertical: true)
          }

          HStack(spacing: 6) {
            if !item.conference.source.isEmpty, let url = URL(string: item.conference.source) {
              Link(destination: url) {
                HStack(spacing: 3) {
                  Text(L10n.text("官网", "Website", lang: store.lang))
                  Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
              }
            }
            Spacer()
            Button {
              store.update { d in
                if d.muted.contains(item.id) { d.muted.remove(item.id) }
                else { d.muted.insert(item.id) }
              }
            } label: {
              Label(
                store.data.muted.contains(item.id)
                  ? L10n.text("恢复提醒", "Unmute", lang: store.lang)
                  : L10n.text("静音", "Mute", lang: store.lang),
                systemImage: store.data.muted.contains(item.id) ? "bell" : "bell.slash"
              )
            }
            .buttonStyle(QuietButton())

            Button {
              EditorPresenter.shared.conference(store: store, item: item.conference)
            } label: {
              Label(L10n.text("编辑", "Edit", lang: store.lang), systemImage: "pencil")
            }
            .buttonStyle(QuietButton())
          }
          .padding(.top, 1)
        }
        .padding(.top, 2)
      }
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 10)
    .background(hovering ? Palette.cardHover : Color.clear)
    .onHover { hovering = $0 }
    .contextMenu {
      if let date = item.date, let milestone = item.milestone {
        Button {
          let tzLabel = store.tzPref.footerLabel(in: store.lang)
          let localTime = Shixu.dateText(date, "yyyy.MM.dd HH:mm", timeZone: store.displayTimeZone, locale: store.displayLocale)
          let stageTitle = L10n.milestoneTitle(milestone.title, lang: store.lang)
          let summary = "\(item.conference.displayName) · \(stageTitle) · \(localTime) \(tzLabel) (\(milestone.original))"
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(summary, forType: .string)
        } label: {
          Label(L10n.text("复制截稿时间", "Copy Deadline", lang: store.lang), systemImage: "doc.on.doc")
        }
      }
      if !item.conference.source.isEmpty, let url = URL(string: item.conference.source) {
        Button {
          NSWorkspace.shared.open(url)
        } label: {
          Label(L10n.text("打开官网", "Open Website", lang: store.lang), systemImage: "safari")
        }
      }
      Button {
        store.update { d in
          if d.muted.contains(item.id) { d.muted.remove(item.id) }
          else { d.muted.insert(item.id) }
        }
      } label: {
        Label(
          store.data.muted.contains(item.id)
            ? L10n.text("恢复提醒", "Unmute", lang: store.lang)
            : L10n.text("静音", "Mute", lang: store.lang),
          systemImage: store.data.muted.contains(item.id) ? "bell" : "bell.slash"
        )
      }
      Button {
        EditorPresenter.shared.conference(store: store, item: item.conference)
      } label: {
        Label(L10n.text("编辑会议", "Edit Conference", lang: store.lang), systemImage: "pencil")
      }
      Divider()
      Button(role: .destructive) {
        store.update { d in
          d.catalog.conferences.removeAll { $0.id == item.id }
          d.muted.remove(item.id)
        }
      } label: {
        Label(L10n.text("取消关注", "Remove", lang: store.lang), systemImage: "trash")
      }
    }
  }
}

// MARK: - Subscription Summary & Rows

private struct SubscriptionSummarySection: View {
  let store: ReminderStore

  private var subscriptions: [Subscription] { store.data.subscriptions }
  private var lang: AppLanguage { store.lang }

  var activeSubscriptions: [Subscription] {
    subscriptions.filter { $0.status == "active" }
  }

  var totals: [(currency: String, formatted: String)] {
    let map = Subscription.monthlyTotals(subscriptions)
    return map.keys.sorted().map { ($0, Palette.formatAmount(map[$0] ?? 0)) }
  }

  var nextRenewalText: String? {
    guard let next = activeSubscriptions.min(by: { $0.nextRenewal < $1.nextRenewal }) else { return nil }
    let subZone = store.data.timeZone(for: next)
    return Shixu.dateText(
      next.nextRenewal,
      lang.isChinese ? "M月d日 HH:mm" : "MMM d, HH:mm",
      timeZone: subZone,
      locale: store.displayLocale
    )
  }

  var body: some View {
    HStack(alignment: .center, spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text(L10n.text("月均订阅支出", "Monthly Spend", lang: lang))
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(.secondary)
        if totals.isEmpty {
          Text("0")
            .font(.system(size: 20, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
        } else {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            ForEach(totals, id: \.currency) { entry in
              HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(entry.formatted)
                  .font(.system(size: 20, weight: .semibold, design: .rounded))
                  .monospacedDigit()
                Text(entry.currency)
                  .font(.system(size: 11, weight: .semibold))
                  .foregroundStyle(Palette.accent)
              }
            }
          }
        }
      }

      Spacer()

      VStack(alignment: .trailing, spacing: 3) {
        HStack(spacing: 5) {
          Circle()
            .fill(activeSubscriptions.isEmpty ? Color.secondary : Palette.accent)
            .frame(width: 6, height: 6)
          Text(L10n.text("生效中 \(activeSubscriptions.count) 项", "\(activeSubscriptions.count) active", lang: lang))
            .font(.system(size: 11.5, weight: .medium))
        }
        if let nextDate = nextRenewalText {
          Text(L10n.text("下次续费 \(nextDate)", "Next renewal \(nextDate)", lang: lang))
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
        }
      }
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 11)
    .cardSurface()
  }
}

struct SubscriptionRow: View {
  @Bindable var store: ReminderStore
  let item: Subscription
  @State private var expanded = false
  @State private var hovering = false

  var status: String {
    guard item.status == "active" else {
      return L10n.statusTitle(item.status, lang: store.lang)
    }
    let remaining = item.timeRemaining(at: store.now)
    if remaining <= 0 {
      return L10n.text("到期待确认", "Needs Review", lang: store.lang)
    }
    if remaining < 172800 {
      let parts = Shixu.countdown(item.nextRenewal, now: store.now, lang: store.lang)
      return parts.1.isEmpty ? parts.0 : "\(parts.0) \(parts.1)"
    }
    return Shixu.compactCountdown(item.nextRenewal, now: store.now, lang: store.lang)
  }

  private var severityColor: Color {
    guard item.status == "active" else {
      return item.status == "expired" ? Palette.critical : .secondary
    }
    let remaining = item.timeRemaining(at: store.now)
    if remaining <= 86400 { return Palette.critical }
    if remaining <= 7 * 86400 { return Palette.warning }
    return Palette.accent
  }

  private var cycleFill: Double {
    guard item.status == "active" else { return 1.0 }
    let totalSeconds: Double = {
      switch item.cycle {
      case .monthly: return 30 * 86400
      case .quarterly: return 90 * 86400
      case .yearly: return 365 * 86400
      case .custom: return Double(max(1, item.customDays)) * 86400
      }
    }()
    let remaining = max(0, item.timeRemaining(at: store.now))
    return max(0.08, min(1.0 - min(remaining / totalSeconds, 1.0), 0.98))
  }

  private var itemTimeZone: TimeZone {
    store.data.timeZone(for: item)
  }

  var body: some View {
    let needsDecision = item.needsRenewalDecision(at: store.now)
    let isUrgent = item.status == "active" && item.timeRemaining(at: store.now) <= 86400
    VStack(alignment: .leading, spacing: 9) {
      Button {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
          expanded.toggle()
        }
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          HStack(alignment: .center, spacing: 6) {
            Text(item.name)
              .font(Palette.RowFont.title)
              .foregroundStyle(item.status == "active" ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
              .lineLimit(1)

            PlanBadge(
              text: item.cycle == .custom
                ? L10n.text("每 \(item.customDays) 天", "Every \(item.customDays)d", lang: store.lang)
                : item.cycle.title(lang: store.lang)
            )

            Spacer(minLength: 4)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
              Text(Palette.formatAmount(item.amount))
                .font(Palette.RowFont.value)
                .monospacedDigit()
              Text(item.currency)
                .font(Palette.RowFont.caption)
                .foregroundStyle(.secondary)
            }

            Image(systemName: "chevron.down")
              .font(.system(size: 9, weight: .semibold))
              .foregroundStyle(.tertiary)
              .rotationEffect(.degrees(expanded ? 180 : 0))
          }

          HStack(spacing: 8) {
            if item.status == "active" {
              LevelBar(fill: cycleFill, tint: severityColor)
              Text(Shixu.dateText(item.nextRenewal, "MM.dd HH:mm", timeZone: itemTimeZone, locale: store.displayLocale))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
                .fixedSize()
            } else {
              Text(Shixu.dateText(item.nextRenewal, "yyyy.MM.dd HH:mm", timeZone: itemTimeZone, locale: store.displayLocale))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.tertiary)
              Spacer()
            }
            Text(status)
              .font(.system(size: 10.5, weight: (needsDecision || isUrgent) ? .semibold : .regular))
              .foregroundStyle((needsDecision || isUrgent) ? AnyShapeStyle(severityColor) : AnyShapeStyle(.secondary))
              .monospacedDigit()
              .fixedSize()
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.name + (expanded ? L10n.text("，收起", ", collapse", lang: store.lang) : L10n.text("，展开", ", expand", lang: store.lang)))

      if expanded {
        VStack(alignment: .leading, spacing: 7) {
          VStack(alignment: .leading, spacing: 5) {
            HStack {
              Text(L10n.text("到期时间", "Renewal Time", lang: store.lang))
                .foregroundStyle(.secondary)
              Spacer()
              Text(Shixu.dateText(item.nextRenewal, "yyyy.MM.dd HH:mm", timeZone: itemTimeZone, locale: store.displayLocale))
                .font(.system(size: 11, design: .monospaced))
            }
            if !item.details.isEmpty {
              Text(item.details).foregroundStyle(.secondary)
            }
            if !item.notes.isEmpty {
              Text(item.notes).foregroundStyle(.secondary)
            }
          }
          .font(.system(size: 11))
          .padding(9)
          .background(Palette.controlFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

          HStack(spacing: 6) {
            Spacer()
            if item.status == "expired" || (item.status == "active" && !needsDecision && isUrgent) {
              Button {
                store.decide(item, renewed: true)
              } label: {
                Label(L10n.text("记录续费", "Mark Renewed", lang: store.lang), systemImage: "arrow.clockwise")
              }
              .buttonStyle(QuietButton())
            }
            Button {
              EditorPresenter.shared.subscription(store: store, item: item)
            } label: {
              Label(L10n.text("编辑订阅", "Edit", lang: store.lang), systemImage: "pencil")
            }
            .buttonStyle(QuietButton())
          }
        }
        .padding(.top, 2)
      }

      if needsDecision {
        HStack(spacing: 8) {
          HStack(spacing: 5) {
            Circle().fill(Palette.critical).frame(width: 6, height: 6)
            Text(L10n.text("到期确认续费", "Confirm Renewal", lang: store.lang))
              .font(.system(size: 11, weight: .medium))
          }
          Spacer()
          Button(L10n.text("未续费", "Not Renewed", lang: store.lang)) { store.decide(item, renewed: false) }
            .buttonStyle(QuietButton())
          Button(L10n.text("已续费", "Renewed", lang: store.lang)) { store.decide(item, renewed: true) }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(Palette.accent)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Palette.critical.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
      }
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 10)
    .background(hovering ? Palette.cardHover : Color.clear)
    .onHover { hovering = $0 }
    .contextMenu {
      if needsDecision || item.status == "expired" || isUrgent {
        Button {
          store.decide(item, renewed: true)
        } label: {
          Label(L10n.text("标记已续费", "Mark Renewed", lang: store.lang), systemImage: "arrow.clockwise")
        }
      }
      Button {
        EditorPresenter.shared.subscription(store: store, item: item)
      } label: {
        Label(L10n.text("编辑订阅", "Edit Subscription", lang: store.lang), systemImage: "pencil")
      }
      Divider()
      Button(role: .destructive) {
        store.update { $0.subscriptions.removeAll { $0.id == item.id } }
      } label: {
        Label(L10n.text("删除订阅", "Delete", lang: store.lang), systemImage: "trash")
      }
    }
  }
}

// MARK: - Inline CCFDDL Conference Directory Browser

private struct FilterChip: View {
  let title: String
  let selected: Bool
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 11, weight: selected ? .semibold : .regular))
        .foregroundStyle(selected ? AnyShapeStyle(Palette.accentText) : (hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)))
        .lineLimit(1)
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(
          selected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(hovering ? Palette.controlHover : Palette.controlFill),
          in: Capsule()
        )
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct ConferenceCatalogView: View {
  @Bindable var store: ReminderStore
  @State private var query = ""
  @State private var selectedRank = "ALL"
  @State private var selectedSub = "ALL"
  @State private var allItems: [CCFDDL.DirectoryItem] = []
  @FocusState private var catalogSearchFocused: Bool

  private var trimmedQuery: String {
    query.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var filteredItems: [CCFDDL.DirectoryItem] {
    let q = trimmedQuery.lowercased()
    let tracked = store.trackedSeriesKeys
    return allItems.filter { item in
      if selectedRank == "TRACKED" {
        if !tracked.contains(item.id) { return false }
      } else if selectedRank != "ALL" && item.ccfRank != selectedRank {
        return false
      }
      if selectedSub != "ALL" && item.sub != selectedSub {
        return false
      }
      if !q.isEmpty {
        let hit = item.title.lowercased().contains(q)
          || item.description.lowercased().contains(q)
          || item.fieldName.lowercased().contains(q)
          || item.shortFieldName.lowercased().contains(q)
          || CCFDDL.domainFullTitle(item.sub, lang: .en).lowercased().contains(q)
          || CCFDDL.domainShortTitle(item.sub, lang: .en).lowercased().contains(q)
          || item.sub.lowercased().contains(q)
        if !hit { return false }
      }
      return true
    }
  }

  private func rebuildItems() {
    guard let feed = store.ccfddlFeed else {
      allItems = []
      return
    }
    allItems = CCFDDL.directoryItems(from: feed, now: store.now)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Palette.Spacing.m) {
      // Search field
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 11.5, weight: .medium))
          .foregroundStyle(.secondary)
        TextField(L10n.text("搜索会议简称、全称或方向…", "Search venue, full name, or field…", lang: store.lang), text: $query)
          .textFieldStyle(.plain)
          .font(.system(size: 12))
          .focused($catalogSearchFocused)
          .onKeyPress(.escape) {
            if !query.isEmpty {
              query = ""
              return .handled
            }
            return .ignored
          }
        if !query.isEmpty {
          Button { query = "" } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 11.5))
              .foregroundStyle(.tertiary)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(L10n.text("清除搜索", "Clear search", lang: store.lang))
        }
      }
      .padding(.horizontal, 9)
      .padding(.vertical, 6)
      .background(Palette.controlFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(Palette.hairline, lineWidth: 0.5)
      )

      // CCF Rank & Watchlist filter row
      HStack(spacing: 5) {
        FilterChip(title: L10n.text("全部", "All", lang: store.lang), selected: selectedRank == "ALL") { selectedRank = "ALL" }
        FilterChip(title: "CCF A", selected: selectedRank == "A") { selectedRank = "A" }
        FilterChip(title: "CCF B", selected: selectedRank == "B") { selectedRank = "B" }
        FilterChip(title: "CCF C", selected: selectedRank == "C") { selectedRank = "C" }
        Spacer(minLength: 2)
        FilterChip(title: L10n.text("已关注", "Tracked", lang: store.lang), selected: selectedRank == "TRACKED") { selectedRank = "TRACKED" }
      }

      // Research domain horizontal chips
      ScrollView(.horizontal) {
        HStack(spacing: 5) {
          FilterChip(title: L10n.text("全部方向", "All Fields", lang: store.lang), selected: selectedSub == "ALL") { selectedSub = "ALL" }
          ForEach(CCFDDL.domains) { domain in
            FilterChip(title: domain.shortTitle(lang: store.lang), selected: selectedSub == domain.code) {
              selectedSub = domain.code
            }
          }
        }
      }
      .scrollIndicators(.hidden)

      // Status strip
      HStack(spacing: 6) {
        Text(
          L10n.text(
            "共 \(filteredItems.count) 个会议 · 已关注 \(store.trackedSeriesKeys.count) 个",
            "\(filteredItems.count) venues · \(store.trackedSeriesKeys.count) tracked",
            lang: store.lang
          )
        )
        .font(.system(size: 10.5))
        .foregroundStyle(.secondary)
        Spacer()
        Button {
          Task {
            await store.loadDirectory(force: true)
            rebuildItems()
          }
        } label: {
          HStack(spacing: 3) {
            Image(systemName: "arrow.clockwise")
              .font(.system(size: 9.5, weight: .semibold))
            Text(
              store.directoryLoading
                ? L10n.text("加载中…", "Loading…", lang: store.lang)
                : L10n.text("刷新目录", "Refresh", lang: store.lang)
            )
            .font(.system(size: 10.5, weight: .medium))
          }
          .foregroundStyle(Palette.accent)
        }
        .buttonStyle(.plain)
        .disabled(store.directoryLoading)
      }
      .padding(.horizontal, 2)

      // Scrollable results list
      if allItems.isEmpty && store.directoryLoading {
        VStack(spacing: 8) {
          ProgressView()
            .controlSize(.small)
          Text(L10n.text("正在加载 CCFDDL 会议目录…", "Loading CCFDDL directory…", lang: store.lang))
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface()
      } else if allItems.isEmpty && store.directoryError != nil {
        VStack(spacing: 8) {
          Image(systemName: "wifi.exclamationmark")
            .font(.system(size: 18, weight: .light))
            .foregroundStyle(.secondary)
          Text(store.directoryError ?? L10n.text("未能加载目录", "Failed to load directory", lang: store.lang))
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
          HStack(spacing: 8) {
            Button(L10n.text("重试", "Retry", lang: store.lang)) {
              Task {
                await store.loadDirectory(force: true)
                rebuildItems()
              }
            }
            .buttonStyle(QuietButton())
            Button(L10n.text("手动新建", "Add Custom", lang: store.lang)) {
              EditorPresenter.shared.conference(store: store, item: nil, initialName: trimmedQuery)
            }
            .buttonStyle(QuietButton())
          }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface()
      } else if filteredItems.isEmpty {
        VStack(spacing: 8) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 18, weight: .light))
            .foregroundStyle(.secondary)
          Text(L10n.text("没有匹配的会议", "No Matching Conferences", lang: store.lang))
            .font(.system(size: 12.5, weight: .medium))
          Text(
            trimmedQuery.isEmpty
              ? L10n.text("试试切换 CCF 等级或研究方向", "Try another CCF rank or research field", lang: store.lang)
              : L10n.text("CCFDDL 未收录该名称，也可以手动新建", "Not found in CCFDDL — you can add it manually", lang: store.lang)
          )
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          if !trimmedQuery.isEmpty {
            Button(L10n.text("手动新建「\(trimmedQuery)」", "Add “\(trimmedQuery)”", lang: store.lang)) {
              EditorPresenter.shared.conference(store: store, item: nil, initialName: trimmedQuery)
            }
            .buttonStyle(QuietButton())
          }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface()
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
              DirectoryConferenceRow(
                store: store,
                item: item,
                tracked: store.isTracking(seriesKey: item.id),
                onToggle: { store.toggleTracking(item.series) }
              )
              if index < filteredItems.count - 1 {
                Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)
              }
            }
          }
        }
        .scrollIndicators(.hidden)
        .cardSurface()
      }
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 6)
    .onAppear {
      rebuildItems()
    }
    .task {
      await store.loadDirectory()
      rebuildItems()
    }
    .onChange(of: store.ccfddlFeed?.conferences.count) { _, _ in
      rebuildItems()
    }
  }
}

private struct DirectoryConferenceRow: View {
  let store: ReminderStore
  let item: CCFDDL.DirectoryItem
  let tracked: Bool
  let onToggle: () -> Void
  @State private var hoveringRow = false
  @State private var hoveringAction = false

  private var rankTint: Color? {
    switch item.ccfRank {
    case "A": return Palette.accent
    case "B": return Palette.warning
    default: return nil
    }
  }

  private var deadlineHint: String {
    guard let date = item.nextDeadline else { return L10n.text("待公布", "TBA", lang: store.lang) }
    let d = Shixu.dateText(date, "MM.dd", timeZone: store.displayTimeZone, locale: store.displayLocale)
    return L10n.text("\(d) 截稿", "Due \(d)", lang: store.lang)
  }

  var body: some View {
    let shortField = CCFDDL.domainShortTitle(item.sub, lang: store.lang)
    let fullField = CCFDDL.domainFullTitle(item.sub, lang: store.lang)
    HStack(alignment: .center, spacing: 8) {
      VStack(alignment: .leading, spacing: 3.5) {
        HStack(spacing: 5) {
          Text(item.title)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)

          if item.ccfRank != "N" {
            PlanBadge(text: "CCF \(item.ccfRank)", tint: rankTint)
          }

          if !shortField.isEmpty {
            PlanBadge(text: shortField)
          }
        }

        HStack(spacing: 6) {
          Text(item.description.isEmpty ? fullField : item.description)
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
          Spacer(minLength: 4)
          Text(deadlineHint)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(item.nextDeadline == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
            .fixedSize()
        }
      }

      Button(action: onToggle) {
        HStack(spacing: 3) {
          Image(systemName: tracked ? (hoveringAction ? "xmark" : "checkmark") : "plus")
            .font(.system(size: 9, weight: .bold))
          Text(
            tracked
              ? (hoveringAction ? L10n.text("取消", "Remove", lang: store.lang) : L10n.text("已关注", "Tracked", lang: store.lang))
              : L10n.text("关注", "Track", lang: store.lang)
          )
          .font(.system(size: 10.5, weight: .medium))
        }
        .foregroundStyle(
          tracked
            ? (hoveringAction ? AnyShapeStyle(Palette.danger) : AnyShapeStyle(Palette.accent))
            : AnyShapeStyle(Palette.accentText)
        )
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
          tracked
            ? (hoveringAction ? Palette.danger.opacity(0.14) : Palette.accent.opacity(0.14))
            : Palette.accent,
          in: Capsule()
        )
        .fixedSize()
      }
      .buttonStyle(.plain)
      .onHover { hoveringAction = $0 }
      .accessibilityLabel(tracked ? L10n.text("取消关注 \(item.title)", "Untrack \(item.title)", lang: store.lang) : L10n.text("关注 \(item.title)", "Track \(item.title)", lang: store.lang))
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 8.5)
    .background(hoveringRow ? Palette.cardHover : Color.clear)
    .onHover { hoveringRow = $0 }
  }
}
