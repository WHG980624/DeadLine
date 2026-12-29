import SwiftUI

enum QuotaDisplay {
  struct Records {
    var today: [QuotaSignal] = []
    var issuedToday: [QuotaSignal] = []
    var history: [QuotaSignal] = []
  }

  // Recompute from the same cache when the clock or display zone changes.
  // Crossing a forecast, a personal timer or a credit deadline never confirms a reset.
  static func records(_ signals: [QuotaSignal], now: Date, zone: TimeZone) -> Records {
    guard let start = QuotaTracking.day(containing: now, zone: zone)?.start else { return Records() }
    var records = Records()
    let completed = signals.filter { $0.kind == .completed && $0.scope != .unspecified }
      .sorted { ($0.recordedAt ?? .distantPast) > ($1.recordedAt ?? .distantPast) }
    for signal in completed {
      guard let date = signal.recordedAt, date <= now else { continue }
      if date < start {
        records.history.append(signal)
      } else if signal.scope == .credit {
        records.issuedToday.append(signal)
      } else {
        records.today.append(signal)
      }
    }
    return records
  }

  static func dateTime(_ date: Date, now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    let sameYear = cal.component(.year, from: date) == cal.component(.year, from: now)
    let format: String
    if lang.isChinese {
      format = sameYear ? "M月d日 HH:mm" : "yyyy年M月d日 HH:mm"
    } else {
      format = sameYear ? "MMM d, HH:mm" : "MMM d, yyyy HH:mm"
    }
    return Shixu.dateText(date, format, timeZone: zone, locale: locale)
  }

  static func dateOnly(_ date: Date, now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    let sameYear = cal.component(.year, from: date) == cal.component(.year, from: now)
    let format: String
    if lang.isChinese {
      format = sameYear ? "M月d日" : "yyyy年M月d日"
    } else {
      format = sameYear ? "MMM d" : "MMM d, yyyy"
    }
    return Shixu.dateText(date, format, timeZone: zone, locale: locale)
  }

  static func syncClock(_ date: Date, now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    if cal.isDate(date, inSameDayAs: now) {
      return Shixu.dateText(date, "HH:mm", timeZone: zone, locale: locale)
    }
    return dateTime(date, now: now, lang: lang, zone: zone, locale: locale)
  }

  // Keep the precision of a date separate from its value. The compact header
  // shows both, while the credit row uses a single phrase.
  struct Timing {
    enum Precision { case exact, estimate, by, unknown }
    let value: String
    let precision: Precision
    var day: Date? = nil
    var clockRange: String? = nil

    func phrase(_ lang: AppLanguage) -> String {
      switch precision {
      case .exact, .unknown: return value
      case .estimate: return lang.isChinese ? "大概是 \(value)" : "Around \(value)"
      case .by: return lang.isChinese ? "大概是 \(value) 前" : "By around \(value)"
      }
    }
  }

  static func timing(_ signal: QuotaSignal?, loading: Bool, hasSnapshot: Bool,
                     now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> Timing {
    let zh = lang.isChinese
    func stamp(_ date: Date) -> String {
      dateTime(date, now: now, lang: lang, zone: zone, locale: locale)
    }
    guard let s = signal else {
      if !hasSnapshot {
        let text = loading ? (zh ? "查询中…" : "Checking…") : (zh ? "暂无数据" : "No data")
        return Timing(value: text, precision: .unknown)
      }
      return Timing(value: zh ? "未发布" : "Not announced", precision: .unknown)
    }
    if let exact = s.exactAt, s.startsAt == nil, s.endsAt == nil {
      return Timing(value: stamp(exact), precision: .exact, day: exact)
    }
    if s.dateOnly == true, let target = s.estimatedAt ?? s.startsAt ?? s.endsAt {
      let day = dateOnly(target, now: now, lang: lang, zone: zone, locale: locale)
      return Timing(value: day, precision: .estimate, day: target)
    }
    if let start = s.startsAt, let end = s.endsAt {
      var cal = Calendar(identifier: .gregorian)
      cal.timeZone = zone
      if cal.isDate(start, inSameDayAs: end) {
        let endClock = Shixu.dateText(end, "HH:mm", timeZone: zone, locale: locale)
        let startClock = Shixu.dateText(start, "HH:mm", timeZone: zone, locale: locale)
        return Timing(value: "\(stamp(start))–\(endClock)", precision: .estimate,
                      day: start, clockRange: "\(startClock)–\(endClock)")
      }
      let separator = zh ? " 至 " : " – "
      return Timing(value: stamp(start) + separator + stamp(end), precision: .estimate)
    }
    if let approx = s.estimatedAt {
      return Timing(value: stamp(approx), precision: .estimate, day: approx)
    }
    if let end = s.endsAt {
      return Timing(value: stamp(end), precision: .by)
    }
    return Timing(value: zh ? "时间待定" : "Time TBD", precision: .unknown)
  }

  static func upcomingText(_ signal: QuotaSignal?, loading: Bool, hasSnapshot: Bool,
                           now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    timing(signal, loading: loading, hasSnapshot: hasSnapshot, now: now, lang: lang, zone: zone, locale: locale)
      .phrase(lang)
  }

  static func completedText(_ signal: QuotaSignal, now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    if let when = signal.recordedAt {
      return dateTime(when, now: now, lang: lang, zone: zone, locale: locale)
    }
    return lang.isChinese ? "已重置" : "Completed"
  }
}

struct QuotaRefreshControl: View {
  let store: ReminderStore

  private var updateText: String {
    let updated = store.quotaCache.values.map(\.checkedAt).max()
    if store.quotaLoading { return store.lang.isChinese ? "刷新中…" : "Refreshing…" }
    guard let updated else { return store.lang.isChinese ? "刷新" : "Refresh" }
    let time = QuotaDisplay.syncClock(updated, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
    return store.lang.isChinese ? "更新于 \(time)" : "Updated \(time)"
  }

  var body: some View {
    let title = L10n.text("刷新额度重置信息", "Refresh quota resets", lang: store.lang)
    let text = updateText
    HStack(spacing: Palette.Spacing.s) {
      if !store.quotaLoading, let updated = store.quotaCache.values.map(\.checkedAt).max() {
        let stamp = QuotaDisplay.syncClock(updated, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
        ViewThatFits(in: .horizontal) {
          Text(stamp).fixedSize()
          Color.clear.frame(width: 0, height: 0)
        }
        .font(Palette.RowFont.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
        .help(text)
      }
      CircleIconButton(symbol: "arrow.clockwise", title: title) {
        Task { await store.refreshQuotaFeeds(force: true) }
      }
      .opacity(store.quotaLoading ? 0 : 1)
      .overlay {
        if store.quotaLoading {
          ProgressView().controlSize(.small).accessibilityHidden(true)
        }
      }
      .disabled(store.quotaLoading || store.blocked)
      .accessibilityValue(text)
      .help("\(title) · \(text)")
      .fixedSize()
    }
  }
}

struct NaturalResetSettings: View {
  let store: ReminderStore
  @State private var editing: QuotaFeed?
  @State private var selection = Date()

  private func t(_ zh: String, _ en: String) -> String {
    L10n.text(zh, en, lang: store.lang)
  }

  private func saved(_ feed: QuotaFeed) -> Date? {
    guard let due = store.data.naturalResetDates?[feed.rawValue], due > store.now else { return nil }
    return due
  }

  var body: some View {
    let enabled = store.data.quotaNotificationsEnabled != false
    let zone = store.tzPref.footerLabel(in: store.lang)
    let count = store.data.selectedQuotaFeeds.compactMap(saved).count
    DisclosureGroup {
      VStack(alignment: .leading, spacing: Palette.Spacing.m) {
        Text(t("按\(zone)填写账号显示的下次刷新时间。仅提前 30 分钟提醒一次，不计入额外重置记录。",
               "Enter the next reset shown in your account (\(zone)). One alert 30 minutes before. No entry in extra reset history."))
          .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !enabled {
          Text(t("重置通知已关闭。", "Reset notifications are off.")).foregroundStyle(.secondary)
        }
        ForEach(store.data.selectedQuotaFeeds, id: \.rawValue) { feed in
          let due = saved(feed)
          Divider().opacity(0.45)
          Button {
            if editing == feed { editing = nil }
            else {
              selection = due ?? store.now.addingTimeInterval(3600)
              editing = feed
            }
          } label: {
            HStack(spacing: 6) {
              Text(feed.name).fontWeight(.medium)
              Spacer()
              if let due {
                Text(QuotaDisplay.dateTime(due, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale))
                  .monospacedDigit().foregroundStyle(.secondary)
              }
              Image(systemName: due == nil ? "plus.circle" : "pencil").foregroundStyle(.secondary)
            }
            .frame(minHeight: 22)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityHint(due == nil ? t("添加提醒", "Add reminder") : t("编辑提醒", "Edit reminder"))
          if editing == feed {
            DatePicker(t("自然重置时间", "Routine reset time"), selection: $selection,
                       displayedComponents: [.date, .hourAndMinute])
              .labelsHidden().datePickerStyle(.field).environment(\.timeZone, store.displayTimeZone)
              .environment(\.locale, store.displayLocale)
            HStack {
              if due != nil {
                Button(t("移除", "Remove"), role: .destructive) {
                  if store.update({ $0.setNaturalReset(nil, for: feed, now: Date()) }) { editing = nil }
                }
              }
              Spacer()
              Button(t("取消", "Cancel")) { editing = nil }
              let minute = Calendar.current.dateInterval(of: .minute, for: selection)?.start ?? selection
              Button(t("保存", "Save")) {
                guard minute > Date() else { return }
                if store.update({ $0.setNaturalReset(minute, for: feed, now: Date()) }) { editing = nil }
              }
              .disabled(!enabled || minute <= store.now || minute == due)
            }
          }
        }
      }
      .padding(.top, Palette.Spacing.m)
      .font(Palette.RowFont.detail)
      .controlSize(.small)
    } label: {
      HStack {
        Text(t("自然重置提醒", "Routine reset reminders"))
        Spacer()
        Text(count == 0 ? t("可选", "Optional") : t("已设置 \(count) 个", "\(count) saved"))
          .font(Palette.RowFont.caption).foregroundStyle(.secondary)
      }
      .font(.system(size: 12.5))
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, 9)
    .cardSurface()
  }
}

private struct QuotaIcon: View {
  let platform: QuotaFeed

  // Use the same artwork on every Mac, independent of installed clients.
  private static let icons = Dictionary(uniqueKeysWithValues: QuotaFeed.allCases.compactMap { feed -> (QuotaFeed, NSImage)? in
    guard let url = feed.iconURL(), let icon = NSImage(contentsOf: url) else { return nil }
    return (feed, icon)
  })

  var body: some View {
    Group {
      if let icon = Self.icons[platform] {
        Image(nsImage: icon).resizable().interpolation(.high)
      } else {
        Image(systemName: "arrow.triangle.2.circlepath")
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .background(Palette.controlFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
      }
    }
    .frame(width: 34, height: 34)
    .accessibilityHidden(true)
  }
}

struct QuotaPlatformPicker: View {
  let store: ReminderStore
  let close: () -> Void
  @State private var chosen: Set<QuotaFeed>

  init(store: ReminderStore, close: @escaping () -> Void) {
    self.store = store
    self.close = close
    _chosen = State(initialValue: Set(store.data.selectedQuotaFeeds))
  }

  private func t(_ zh: String, _ en: String) -> String {
    L10n.text(zh, en, lang: store.lang)
  }

  private var removesPersonalReminder: Bool {
    store.data.selectedQuotaFeeds.contains {
      !chosen.contains($0) && (store.data.naturalResetDates?[$0.rawValue] ?? .distantPast) > store.now
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(t("选择平台", "Choose platforms"))
          .font(.system(size: 13, weight: .semibold))
        Spacer()
        Button(t("取消", "Cancel"), action: close).buttonStyle(QuietButton())
        Button(t("完成", "Done")) {
          guard store.update({ $0.selectQuotaFeeds(chosen) }) else { return }
          close()
          if !chosen.isEmpty { Task { await store.refreshQuotaFeeds() } }
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
        .disabled(store.blocked)
      }
      .padding(.horizontal, 2)
      VStack(spacing: 0) {
        ForEach(QuotaFeed.allCases, id: \.rawValue) { feed in
          Toggle(isOn: Binding(
            get: { chosen.contains(feed) },
            set: { on in
              if on { chosen.insert(feed) } else { chosen.remove(feed) }
            }
          )) {
            HStack(spacing: 8) {
              QuotaIcon(platform: feed)
              Text(feed.name).font(.system(size: 13, weight: .medium))
              Spacer(minLength: 4)
            }
          }
          .toggleStyle(.switch)
          .controlSize(.small)
          .padding(.vertical, 7)
          if feed != QuotaFeed.allCases.last { Divider().opacity(0.48).padding(.leading, 42) }
        }
      }
      .padding(.horizontal, 12)
      .cardSurface()
      Text(removesPersonalReminder
        ? t("移除平台也会取消它的自然重置提醒。", "Removing a platform also cancels its personal reset reminder.")
        : t("只检查所选平台的公开重置公告。", "Only selected platforms are checked for reset announcements."))
        .font(Palette.RowFont.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 3)
    }
  }
}

struct QuotaPanel: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorSchemeContrast) private var contrast
  let store: ReminderStore
  @State private var hovering: QuotaFeed?
  @State private var expandedHistory: Set<QuotaFeed> = []

  private func t(_ zh: String, _ en: String) -> String {
    L10n.text(zh, en, lang: store.lang)
  }

  private func feedLabel(_ value: String) -> String {
    let parts = value.components(separatedBy: " / ")
    guard parts.count == 2, parts[0].range(of: "\\p{Han}", options: .regularExpression) != nil else { return value }
    return t(parts[0], parts[1])
  }

  private func modelSummary(_ signal: QuotaSignal) -> String? {
    let models = signal.models
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .map(feedLabel)
    guard !models.isEmpty else { return nil }
    return models.joined(separator: t("、", ", "))
  }

  private func isElapsed(_ signal: QuotaSignal) -> Bool {
    let upper = signal.endsAt ?? (signal.startsAt == nil ? (signal.exactAt ?? (signal.dateOnly == true ? signal.estimatedAt?.addingTimeInterval(86400) : signal.estimatedAt)) : nil)
    return upper.map { $0 <= store.now } ?? false
  }

  private func sortTime(_ signal: QuotaSignal) -> Date {
    signal.exactAt ?? signal.estimatedAt ?? signal.startsAt ?? signal.endsAt ?? .distantFuture
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Palette.Spacing.l) {
      ForEach(store.data.selectedQuotaFeeds, id: \.rawValue) { platform in
        platformCard(platform)
      }
    }
  }

  private func platformCard(_ platform: QuotaFeed) -> some View {
    let snapshot = store.quotaCache[platform.rawValue]
    let signals = snapshot?.signals ?? []
    let issue = store.quotaIssues[platform.rawValue]

    let scheduledNext = signals
      .filter { $0.kind == .scheduled && $0.scope != .credit && !isElapsed($0) }
      .sorted { sortTime($0) < sortTime($1) }
      .first
    let forecastNext = signals
      .filter { $0.kind == .forecast && !isElapsed($0) }
      .sorted { sortTime($0) < sortTime($1) }
      .first
    let upcoming = scheduledNext ?? forecastNext

    let records = QuotaDisplay.records(signals, now: store.now, zone: store.displayTimeZone)
    let today = records.today.first
    let lastReset = records.history.first
    let earlierResets = Array(records.history.dropFirst())
    let isHistoryExpanded = expandedHistory.contains(platform)

    let creditUpcoming = signals
      .filter { $0.scope == .credit && $0.kind == .scheduled && !isElapsed($0) }
      .sorted { sortTime($0) < sortTime($1) }
      .first

    let timing = QuotaDisplay.timing(upcoming, loading: store.quotaLoading, hasSnapshot: snapshot != nil,
                                     now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
    let name = platform.name
    let announcement = platform == .claude && today == nil && records.issuedToday.isEmpty && lastReset?.scope == .credit ? lastReset : nil
    let subtitle = announcement != nil ? t("最新公告", "Latest post") : t("额外重置", "Extra reset")
    let scope = today.flatMap { modelSummary($0) ?? $0.audienceLabel(store.lang) }
    let showNext = today != nil && upcoming != nil

    return VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 6) {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: Palette.Spacing.m) {
            identity(platform, subtitle: subtitle, scope: scope)
            Spacer(minLength: 0)
            headline(timing, today: today, announcement: announcement, failed: issue != nil && snapshot == nil)
          }
          VStack(alignment: .leading, spacing: 6) {
            identity(platform, subtitle: subtitle, scope: scope)
            headline(timing, today: today, announcement: announcement, failed: issue != nil && snapshot == nil, stacked: true)
          }
        }
        if today == nil, let upcoming, let models = modelSummary(upcoming) {
          modelText(models).padding(.leading, 4)
        }
        if issue != nil, let snapshot {
          let time = QuotaDisplay.syncClock(snapshot.checkedAt, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
          Label {
            Text(t("同步失败，显示 \(time) 的记录", "Sync failed. Showing data from \(time)."))
          } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
          }
          .font(Palette.RowFont.detail)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        } else if platform == .claude, snapshot?.isCurrent == false, !store.quotaLoading {
          Text(t("正在显示缓存记录", "Showing cached records"))
            .font(Palette.RowFont.detail)
            .foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, Palette.Spacing.l)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
      .contentShape(Rectangle())
      .contextMenu {
        if let source = (today ?? announcement ?? upcoming)?.sourceURL, source.scheme == "https" {
          Link(t("查看原始公告", "View source announcement"), destination: source)
        }
        Link(t("查看重置记录", "View reset tracker"), destination: platform.creditURL)
      }
      .help(t("右键查看来源", "Right-click to view source") + " · " + (platform.creditURL.host ?? name))

      if showNext || creditUpcoming != nil || lastReset != nil || records.today.count > 1 || !records.issuedToday.isEmpty {
        Divider().opacity(0.45)
        VStack(alignment: .leading, spacing: Palette.Spacing.m) {
          if showNext, let upcoming {
            let models = modelSummary(upcoming).map { " · \($0)" } ?? ""
            summaryLine(t("下次预告", "Next reset") + models, timing.phrase(store.lang))
          }
          ForEach(records.today.dropFirst(), id: \.id) { item in
            record(item, latest: false, today: true)
          }
          ForEach(records.issuedToday, id: \.id) { item in
            record(item, latest: false, today: true)
          }
          if let creditUpcoming {
            summaryLine(t("重置券", "Reset credit"), QuotaDisplay.upcomingText(creditUpcoming, loading: false, hasSnapshot: true, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale))
          }
          if let announcement {
            summaryLine(t("适用范围", "Applies to"), announcement.audienceLabel(store.lang) ?? t("详见公告", "See announcement"))
          } else if let lastReset {
            record(lastReset, latest: true)
          }
        }
        .font(Palette.RowFont.detail)
        .padding(.top, Palette.Spacing.m)
        .padding(.bottom, earlierResets.isEmpty ? Palette.Spacing.l : 1)
      }

      if !earlierResets.isEmpty {
        historyButton(platform, name: name, count: earlierResets.count, expanded: isHistoryExpanded)
        if isHistoryExpanded {
          Divider().opacity(0.45)
          VStack(spacing: Palette.Spacing.m) {
            ForEach(earlierResets, id: \.id) { record($0, latest: false) }
            Link(destination: platform.creditURL) {
              HStack(spacing: 4) {
                Text(platform.creditURL.host ?? name)
                Image(systemName: "arrow.up.right").imageScale(.small)
              }
            }
            .font(Palette.RowFont.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(t("打开 \(name) 重置记录来源", "Open \(name) reset tracker"))
          }
          .padding(.vertical, Palette.Spacing.l)
          .transition(.opacity)
        }
      }
    }
    .padding(.horizontal, Palette.Spacing.xl)
    .cardSurface()
    .overlay {
      if contrast == .increased {
        Palette.cardShape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
      }
    }
  }

  private func summaryLine(_ title: String, _ value: String) -> some View {
    let label = Text(title).foregroundStyle(.secondary)
    let text = Text(value).monospacedDigit()
    return ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline, spacing: Palette.Spacing.m) {
        label
        Spacer(minLength: 0)
        text
      }
      VStack(alignment: .leading, spacing: 3) {
        label
        text
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }

  private func identity(_ platform: QuotaFeed, subtitle: String, scope: String?) -> some View {
    HStack(spacing: Palette.Spacing.s) {
      QuotaIcon(platform: platform)
      VStack(alignment: .leading, spacing: 2) {
        Text(platform.name).font(Palette.RowFont.title)
        Text(scope.map { "\(subtitle) · \($0)" } ?? subtitle)
          .font(Palette.RowFont.caption).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private func estimatedLabel(_ day: Date?) -> String {
    if let day {
      var cal = Calendar(identifier: .gregorian)
      cal.timeZone = store.displayTimeZone
      if cal.isDate(day, inSameDayAs: store.now) { return t("预计今天", "Expected today") }
      if let tomorrow = cal.date(byAdding: .day, value: 1, to: store.now), cal.isDate(day, inSameDayAs: tomorrow) {
        return t("预计明天", "Expected tomorrow")
      }
    }
    return t("预计", "Estimated")
  }

  @ViewBuilder
  private func headline(_ timing: QuotaDisplay.Timing, today: QuotaSignal?, announcement: QuotaSignal?, failed: Bool, stacked: Bool = false) -> some View {
    if failed {
      Label {
        Text(t("同步失败", "Sync failed"))
      } icon: {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.warning)
      }
      .font(Palette.RowFont.detail)
    } else if let today, let date = today.recordedAt {
      let time = Shixu.dateText(date, "HH:mm", timeZone: store.displayTimeZone, locale: store.displayLocale)
      VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
        HStack(spacing: 4) {
          Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(contrast == .standard ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.primary))
            .font(.system(size: 11.5))
          Text(t("已重置", "Reset"))
        }
        .font(Palette.RowFont.value)
        Text(today.recordedAt == today.publishedAt ? t("今天 \(time) 公告", "Posted today at \(time)") : t("今天 \(time)", "Today at \(time)"))
          .font(Palette.RowFont.caption).monospacedDigit().foregroundStyle(.secondary)
      }
    } else if announcement == nil && timing.precision == .unknown {
      Text(timing.value)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
    } else {
      let value = announcement.map {
        QuotaDisplay.completedText($0, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
      } ?? timing.clockRange ?? timing.value
      VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
        Text(value)
          .font(Palette.RowFont.value)
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)
        Group {
          if let announcement {
            let expired = announcement.creditExpiresAt.map { $0 <= store.now } ?? false
            Label(expired ? t("重置券已过期", "Credit expired") : t("发放重置券", "Credit issued"), systemImage: "ticket")
          } else {
            switch timing.precision {
            case .exact:
              Label(t("已确定", "Confirmed"), systemImage: "checkmark.circle.fill")
            case .estimate:
              if timing.clockRange != nil, let day = timing.day {
                let date = QuotaDisplay.dateOnly(day, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
                Label(t("预计 \(date)", "Expected \(date)"), systemImage: "clock")
              } else {
                Label(estimatedLabel(timing.day), systemImage: "clock")
              }
            case .by:
              Text(t("预计在此之前", "Expected by this time"))
            case .unknown:
              EmptyView()
            }
          }
        }
        .foregroundStyle(timing.precision == .exact && contrast == .standard ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.secondary))
        .font(Palette.RowFont.caption)
      }
    }
  }

  private func modelText(_ text: String) -> some View {
    Text(text)
      .font(Palette.RowFont.detail)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func record(_ item: QuotaSignal, latest: Bool, today: Bool = false) -> some View {
    let date = item.recordedAt
    let day = date.map { QuotaDisplay.dateOnly($0, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale) }
    let previous = item.scope == .credit ? t("上次发放", "Last issued") : t("上次重置", "Last reset")
    let left = today ? t("今天", "Today") : (latest ? previous : (day ?? t("已重置", "Completed")))
    let right = latest
      ? QuotaDisplay.completedText(item, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
      : date.map { Shixu.dateText($0, "HH:mm", timeZone: store.displayTimeZone, locale: store.displayLocale) }
    let models = item.audienceLabel(store.lang) ?? modelSummary(item)
    let title = Text(left).monospacedDigit().foregroundStyle(.secondary)
    let time = Text(right ?? "")
      .font(.system(size: latest ? 11.5 : 10.5, weight: latest ? .medium : .regular, design: .rounded))
      .monospacedDigit()
    let details = HStack(spacing: 5) {
      if item.scope == .credit { PlanBadge(text: t("重置券", "Credit")) }
      if let models { modelText(models) }
    }

    return ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline, spacing: Palette.Spacing.s) {
        title
        if !latest { Spacer(minLength: 0) }
        if latest, models != nil, item.scope != .credit { Text("·").foregroundStyle(.secondary) }
        details
        if latest { Spacer(minLength: 0) }
        time
      }
      VStack(alignment: .leading, spacing: 3) {
        HStack { title; Spacer(); time }
        details
      }
    }
    .font(Palette.RowFont.detail)
    .accessibilityElement(children: .combine)
    .contentShape(Rectangle())
    .contextMenu {
      if let source = item.sourceURL, source.scheme == "https" {
        Link(t("查看原始公告", "View source announcement"), destination: source)
      }
    }
  }

  private func historyButton(_ platform: QuotaFeed, name: String, count: Int, expanded: Bool) -> some View {
    let label = t("更早记录", "Earlier resets")
    let quantity = t("\(count) 次", "\(count)")
    return Button {
      withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.88)) {
        if expanded { expandedHistory.remove(platform) }
        else { expandedHistory.insert(platform) }
      }
    } label: {
      HStack(spacing: Palette.Spacing.s) {
        Text(label)
        Spacer()
        Text(quantity).font(.system(size: 10.5, design: .rounded)).monospacedDigit()
        Image(systemName: "chevron.right")
          .font(.system(size: 9.5, weight: .semibold))
          .foregroundStyle(.tertiary)
          .rotationEffect(.degrees(expanded ? 90 : 0))
      }
      .font(Palette.RowFont.detail)
      .foregroundStyle(hovering == platform ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
      .frame(minHeight: 25)
      .background(hovering == platform ? Palette.cardHover : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 ? platform : nil }
    .accessibilityLabel("\(name) · \(label)")
    .accessibilityValue(t("\(quantity)，\(expanded ? "已展开" : "已折叠")", "\(quantity), \(expanded ? "expanded" : "collapsed")"))
    .padding(.bottom, 3)
  }
}
