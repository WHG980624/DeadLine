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
          HStack(spacing: 5) {
            Text(option.title)
              .font(.system(size: 12.5, weight: isSelected ? .medium : .regular))
              .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            if option.count > 0 {
              Text("\(option.count)")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isSelected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.tertiary))
            }
          }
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
  @State private var previousSection = 0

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
          .accessibilityLabel("关闭错误提示")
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
          .frame(height: compact ? 440 : 520)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: Palette.Spacing.xxl) {
            if store.section == 0 {
              conferences
            } else if store.section == 1 {
              subscriptions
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
              Text(Shixu.dateText(store.now, "M月d日 EEEE"))
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }
            HStack(spacing: 5) {
              Circle()
                .fill(store.notificationAllowed ? Palette.accent : Palette.warning)
                .frame(width: 5.5, height: 5.5)
              Text((store.notificationAllowed ? "提醒已开启" : "检查通知权限") + " · 北京时间")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .help(store.notificationText)
            }
          }

          Spacer()

          HStack(spacing: 6) {
            if store.section < 2 {
              CircleIconButton(
                symbol: "plus",
                title: store.section == 0 ? "筛选并添加会议" : "添加订阅"
              ) {
                if store.section == 0 {
                  withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                    previousSection = 0
                    store.section = 3
                  }
                } else {
                  EditorPresenter.shared.subscription(store: store, item: nil)
                }
              }
            }
            CircleIconButton(
              symbol: "gearshape",
              title: store.section == 2 ? "返回提醒" : "提醒设置",
              selected: store.section == 2
            ) {
              withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                if store.section == 2 {
                  store.section = previousSection < 2 ? previousSection : 0
                } else {
                  previousSection = store.section < 2 ? store.section : 0
                  store.section = 2
                }
              }
            }
            if !compact {
              CircleIconButton(symbol: "arrow.up.right", title: "收起到菜单栏") {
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
    if store.section < 2 {
      CapsuleSegments(
        options: [
          (0, "会议", upcomingConferenceCount),
          (1, "订阅", activeSubscriptionCount)
        ],
        selection: $store.section
      )
    } else if store.section == 3 {
      ZStack {
        Text("会议目录")
          .font(.system(size: 13.5, weight: .semibold))
        HStack {
          Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
              store.section = previousSection == 2 ? 2 : 0
            }
          } label: {
            Image(systemName: "chevron.backward")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Palette.accent)
              .frame(width: 28, height: 28)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .help("返回")
          .accessibilityLabel("返回")
          Spacer()
          Button {
            EditorPresenter.shared.conference(store: store, item: nil)
          } label: {
            HStack(spacing: 3) {
              Image(systemName: "square.and.pencil")
                .font(.system(size: 10, weight: .semibold))
              Text("手动新建")
                .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Palette.accent.opacity(0.12), in: Capsule())
          }
          .buttonStyle(.plain)
          .help("手动添加 CCFDDL 未收录的会议")
        }
      }
      .frame(height: 28)
    } else {
      ZStack {
        Text("设置")
          .font(.system(size: 13.5, weight: .semibold))
        HStack {
          Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
              store.section = previousSection < 2 ? previousSection : 0
            }
          } label: {
            Image(systemName: "chevron.backward")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Palette.accent)
              .frame(width: 28, height: 28)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .help("返回")
          .accessibilityLabel("返回")
          Spacer()
        }
      }
      .frame(height: 28)
    }
  }

  // MARK: - Conferences Tab

  @ViewBuilder var conferences: some View {
    let timeline = Shixu.conferenceTimeline(store.data.catalog, now: store.now)
    if timeline.isEmpty {
      EmptySectionCard(
        icon: "calendar.badge.plus",
        title: "还没有会议",
        subtitle: "点击右下角 + 从 CCFDDL 目录筛选或手动添加"
      )
    } else {
      ForEach(Shixu.TimingGroup.allCases, id: \.rawValue) { group in
        let items = timeline.filter { $0.group == group }
        if !items.isEmpty {
          ConferenceSection(store: store, group: group, items: items)
        }
      }
    }
  }

  // MARK: - Subscriptions Tab

  @ViewBuilder var subscriptions: some View {
    if store.data.subscriptions.isEmpty {
      EmptySectionCard(
        icon: "creditcard",
        title: "还没有订阅",
        subtitle: "点击右下角 + 添加订阅到期提醒"
      )
    } else {
      SubscriptionSummarySection(subscriptions: store.data.subscriptions, now: store.now)

      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        HStack {
          Text("订阅项目")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
          Spacer()
          Text("\(store.data.subscriptions.count) 项")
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

  var settings: some View {
    VStack(alignment: .leading, spacing: Palette.Spacing.xxl) {
      // Section 1: Conference Reminders
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text("会议提醒")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        VStack(spacing: 0) {
          HStack {
            Label("截稿前推送通知", systemImage: "calendar.badge.clock")
              .font(.system(size: 12.5))
            Spacer()
            Toggle(
              "会议提醒",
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
            Text("全文截稿提前")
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
                  Text("\(day) 天")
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
                .accessibilityLabel("提前 \(day) 天")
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

        Text("首次同步到截稿日期时提醒。摘要/注册、补充材料提前 1 天；睡眠或锁屏时暂缓，恢复使用后只补发仍有效的提醒。")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)
      }

      // Section 2: Subscription Reminders
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text("订阅提醒")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        HStack {
          Label("到期前一天使用 Mac 时提醒", systemImage: "creditcard")
            .font(.system(size: 12.5))
          Spacer()
          Toggle(
            "订阅提醒",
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
        .cardSurface()

        Text("到期当天在订阅卡片内手动确认是否续费")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)
      }

      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        Text("会议数据")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)

        VStack(spacing: 0) {
          SettingsActionRow(
            title: "筛选与管理会议",
            symbol: "line.3.horizontal.decrease.circle",
            trailingText: "已关注 \(store.trackedSeriesKeys.count) 个"
          ) {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
              previousSection = 2
              store.section = 3
            }
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(title: "立即同步 CCFDDL", symbol: "arrow.clockwise", trailingText: store.ccfddlStatus) {
            Task { await store.refreshConferenceFeed(force: true) }
          }
          .disabled(store.ccfddlSyncing || store.blocked)
        }
        .cardSurface()

        Text("仅同步已关注的会议 · 已截止会议保留 30 天")
          .font(.system(size: 10.5))
          .foregroundStyle(.secondary)
          .padding(.horizontal, Palette.Spacing.xl)
      }

      // Section 3: System & Data Actions
      VStack(alignment: .leading, spacing: Palette.Spacing.xs) {
        VStack(spacing: 0) {
          SettingsActionRow(
            title: "检查通知权限",
            symbol: "bell.badge",
            trailingText: store.notificationAllowed ? "已开启" : "去开启",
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
            title: "导出资料…",
            symbol: "square.and.arrow.up"
          ) {
            EditorPresenter.shared.export(store: store)
          }

          Divider().opacity(0.45).padding(.horizontal, Palette.Spacing.xl)

          SettingsActionRow(
            title: "退出 DeadLine",
            symbol: "power",
            destructive: true
          ) {
            NSApp.terminate(nil)
          }
        }
        .cardSurface()

        Text("会议日期核验于 \(store.data.catalog.verifiedOn)")
          .font(.system(size: 10.5))
          .foregroundStyle(.tertiary)
          .padding(.horizontal, Palette.Spacing.xl)
      }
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
  @State private var expanded: Bool
  @State private var hoveringHeader = false

  init(store: ReminderStore, group: Shixu.TimingGroup, items: [Shixu.ConferenceTiming]) {
    self.store = store
    self.group = group
    self.items = items
    _expanded = State(initialValue: group == .upcoming)
  }

  var title: String {
    group == .upcoming ? "即将截止" : (group == .pending ? "待公布" : "已截止")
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
            .rotationEffect(.degrees(expanded ? 90 : 0))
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
      .accessibilityLabel(title + "，" + (expanded ? "收起" : "展开") + "，\(items.count) 场会议")

      if expanded {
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
    guard let date = item.date else { return "待公布" }
    if item.group == .upcoming {
      let diff = date.timeIntervalSince(store.now)
      if diff < 172800 && diff > 0 {
        let parts = Shixu.countdown(date, now: store.now)
        return parts.1.isEmpty ? parts.0 : "\(parts.0) \(parts.1)"
      }
      return Shixu.compactCountdown(date, now: store.now)
    }
    return "已截止"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Button {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
          expanded.toggle()
        }
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          // Row 1: Conference name + year + stage badge + countdown
          HStack(alignment: .center, spacing: 6) {
            Text(item.conference.name)
              .font(.system(size: 13.5, weight: .semibold))
              .foregroundStyle(item.group == .past ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
              .lineLimit(1)

            Text(String(item.conference.year))
              .font(.system(size: 11, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(.secondary)

            if let title = item.milestone?.title {
              PlanBadge(text: title)
            } else if !item.conference.field.isEmpty {
              PlanBadge(text: item.conference.field)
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
              Text(Shixu.dateText(date, "MM.dd HH:mm"))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .fixedSize()
            }
          } else {
            HStack(spacing: 6) {
              if let date = item.date {
                Text(Shixu.dateText(date, "yyyy.MM.dd HH:mm"))
                  .font(.system(size: 10.5, design: .monospaced))
                  .foregroundStyle(.tertiary)
              } else {
                Text(item.conference.meeting.isEmpty ? "投稿日期待公布" : item.conference.meeting)
                  .font(.system(size: 11))
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              Spacer()
              if !item.conference.field.isEmpty && item.milestone != nil {
                Text(item.conference.field)
                  .font(.system(size: 10.5))
                  .foregroundStyle(.tertiary)
              }
            }
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.conference.displayName + "，" + (expanded ? "收起" : "展开"))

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

                Text(stage.label)
                  .font(.system(size: 11, weight: isNext ? .medium : .regular))
                  .foregroundStyle(isNext ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))

                Spacer(minLength: 4)

                if let m = milestone, let date = m.date {
                  Text(Shixu.dateText(date, "yyyy.MM.dd HH:mm"))
                    .font(.system(size: 10.5, weight: isNext ? .medium : .regular, design: .monospaced))
                    .foregroundStyle(isNext ? AnyShapeStyle(severityColor) : AnyShapeStyle(.secondary))
                    .strikethrough(isPassed)
                    .help(m.original)
                } else {
                  Text("待公布")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .help(stage.note)
                }
              }
            }
          }
          .padding(9)
          .background(Palette.controlFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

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
                  Text("官网")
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
                store.data.muted.contains(item.id) ? "恢复提醒" : "静音",
                systemImage: store.data.muted.contains(item.id) ? "bell" : "bell.slash"
              )
            }
            .buttonStyle(QuietButton())

            Button {
              EditorPresenter.shared.conference(store: store, item: item.conference)
            } label: {
              Label("编辑", systemImage: "pencil")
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
  }
}

// MARK: - Subscription Summary & Rows

private struct SubscriptionSummarySection: View {
  let subscriptions: [Subscription]
  let now: Date

  var activeSubscriptions: [Subscription] {
    subscriptions.filter { $0.status == "active" }
  }

  var totals: [(currency: String, formatted: String)] {
    let map = Subscription.monthlyTotals(subscriptions)
    return map.keys.sorted().map { ($0, Palette.formatAmount(map[$0] ?? 0)) }
  }

  var nextRenewalText: String? {
    guard let next = activeSubscriptions.min(by: { $0.nextRenewal < $1.nextRenewal }) else { return nil }
    return Shixu.dateText(next.nextRenewal, "M月d日")
  }

  var body: some View {
    HStack(alignment: .center, spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text("月均订阅支出")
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
          Text("生效中 \(activeSubscriptions.count) 项")
            .font(.system(size: 11.5, weight: .medium))
        }
        if let nextDate = nextRenewalText {
          Text("下次续费 \(nextDate)")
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
      return item.status == "expired" ? "已过期" : (item.status == "cancelled" ? "已取消" : "已暂停")
    }
    let days = item.daysUntilRenewal(at: store.now)
    return days < 0 ? "到期待确认" : (days == 0 ? "今日到期" : (days == 1 ? "明日到期" : "\(days) 天后到期"))
  }

  private var severityColor: Color {
    guard item.status == "active" else {
      return item.status == "expired" ? Palette.critical : .secondary
    }
    let days = item.daysUntilRenewal(at: store.now)
    if days <= 1 { return Palette.critical }
    if days <= 7 { return Palette.warning }
    return Palette.accent
  }

  private var cycleFill: Double {
    guard item.status == "active" else { return 1.0 }
    let totalDays: Double = {
      switch item.cycle {
      case .monthly: return 30
      case .quarterly: return 90
      case .yearly: return 365
      case .custom: return Double(max(1, item.customDays))
      }
    }()
    let remaining = Double(max(0, item.daysUntilRenewal(at: store.now)))
    return max(0.08, min(1.0 - min(remaining / totalDays, 1.0), 0.98))
  }

  var body: some View {
    let needsDecision = item.needsRenewalDecision(at: store.now)
    VStack(alignment: .leading, spacing: 9) {
      Button {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.88)) {
          expanded.toggle()
        }
      } label: {
        VStack(alignment: .leading, spacing: 6) {
          HStack(alignment: .center, spacing: 6) {
            Text(item.name)
              .font(.system(size: 13.5, weight: .semibold))
              .foregroundStyle(item.status == "active" ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
              .lineLimit(1)

            PlanBadge(text: item.cycle == .custom ? "每 \(item.customDays) 天" : item.cycle.title)

            Spacer(minLength: 4)

            HStack(alignment: .firstTextBaseline, spacing: 3) {
              Text(Palette.formatAmount(item.amount))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
              Text(item.currency)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            }

            Image(systemName: "chevron.down")
              .font(.system(size: 9, weight: .semibold))
              .foregroundStyle(.tertiary)
              .rotationEffect(.degrees(expanded ? 180 : 0))
          }

          HStack(spacing: 10) {
            if item.status == "active" {
              LevelBar(fill: cycleFill, tint: severityColor)
            } else {
              Text(Shixu.dateText(item.nextRenewal, "yyyy.MM.dd"))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.tertiary)
              Spacer()
            }
            Text(status)
              .font(.system(size: 10.5, weight: needsDecision ? .semibold : .regular))
              .foregroundStyle(needsDecision ? AnyShapeStyle(severityColor) : AnyShapeStyle(.secondary))
              .fixedSize()
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.name + "，" + (expanded ? "收起" : "展开"))

      if expanded {
        VStack(alignment: .leading, spacing: 7) {
          VStack(alignment: .leading, spacing: 5) {
            HStack {
              Text("到期日期")
                .foregroundStyle(.secondary)
              Spacer()
              Text(Shixu.dateText(item.nextRenewal, "yyyy.MM.dd"))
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
            if item.status == "expired" {
              Button {
                store.decide(item, renewed: true)
              } label: {
                Label("记录续费", systemImage: "arrow.clockwise")
              }
              .buttonStyle(QuietButton())
            }
            Button {
              EditorPresenter.shared.subscription(store: store, item: item)
            } label: {
              Label("编辑订阅", systemImage: "pencil")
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
            Text("到期确认续费")
              .font(.system(size: 11, weight: .medium))
          }
          Spacer()
          Button("未续费") { store.decide(item, renewed: false) }
            .buttonStyle(QuietButton())
          Button("已续费") { store.decide(item, renewed: true) }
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
        TextField("搜索会议简称、全称或方向…", text: $query)
          .textFieldStyle(.plain)
          .font(.system(size: 12))
        if !query.isEmpty {
          Button { query = "" } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 11.5))
              .foregroundStyle(.tertiary)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("清除搜索")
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
        FilterChip(title: "全部", selected: selectedRank == "ALL") { selectedRank = "ALL" }
        FilterChip(title: "CCF A", selected: selectedRank == "A") { selectedRank = "A" }
        FilterChip(title: "CCF B", selected: selectedRank == "B") { selectedRank = "B" }
        FilterChip(title: "CCF C", selected: selectedRank == "C") { selectedRank = "C" }
        Spacer(minLength: 2)
        FilterChip(title: "已关注", selected: selectedRank == "TRACKED") { selectedRank = "TRACKED" }
      }

      // Research domain horizontal chips
      ScrollView(.horizontal) {
        HStack(spacing: 5) {
          FilterChip(title: "全部方向", selected: selectedSub == "ALL") { selectedSub = "ALL" }
          ForEach(CCFDDL.domains) { domain in
            FilterChip(title: domain.shortTitle, selected: selectedSub == domain.code) {
              selectedSub = domain.code
            }
          }
        }
      }
      .scrollIndicators(.hidden)

      // Status strip
      HStack(spacing: 6) {
        Text("共 \(filteredItems.count) 个会议 · 已关注 \(store.trackedSeriesKeys.count) 个")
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
            Text(store.directoryLoading ? "加载中…" : "刷新目录")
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
          Text("正在加载 CCFDDL 会议目录…")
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
          Text(store.directoryError ?? "未能加载目录")
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
          HStack(spacing: 8) {
            Button("重试") {
              Task {
                await store.loadDirectory(force: true)
                rebuildItems()
              }
            }
            .buttonStyle(QuietButton())
            Button("手动新建") {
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
          Text("没有匹配的会议")
            .font(.system(size: 12.5, weight: .medium))
          Text(trimmedQuery.isEmpty ? "试试切换 CCF 等级或研究方向" : "CCFDDL 未收录该名称，也可以手动新建")
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
          if !trimmedQuery.isEmpty {
            Button("手动新建「\(trimmedQuery)」") {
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
    guard let date = item.nextDeadline else { return "待公布" }
    return Shixu.dateText(date, "MM.dd") + " 截稿"
  }

  var body: some View {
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

          if !item.shortFieldName.isEmpty {
            PlanBadge(text: item.shortFieldName)
          }
        }

        HStack(spacing: 6) {
          Text(item.description.isEmpty ? item.fieldName : item.description)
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
          Text(tracked ? (hoveringAction ? "取消" : "已关注") : "关注")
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
      .accessibilityLabel(tracked ? "取消关注 \(item.title)" : "关注 \(item.title)")
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 8.5)
    .background(hoveringRow ? Palette.cardHover : Color.clear)
    .onHover { hoveringRow = $0 }
  }
}
