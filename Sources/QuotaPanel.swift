import SwiftUI

enum QuotaDisplay {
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

  static func upcomingText(_ signal: QuotaSignal?, loading: Bool, hasSnapshot: Bool,
                           now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    let zh = lang.isChinese
    guard let s = signal else {
      if loading && !hasSnapshot {
        return zh ? "查询中…" : "Checking…"
      }
      return zh ? "未发布" : "Not announced"
    }
    if let exact = s.exactAt, s.startsAt == nil, s.endsAt == nil {
      return dateTime(exact, now: now, lang: lang, zone: zone, locale: locale)
    }
    if s.dateOnly == true, let target = s.estimatedAt ?? s.startsAt ?? s.endsAt {
      let day = dateOnly(target, now: now, lang: lang, zone: zone, locale: locale)
      return zh ? "大概是 \(day)" : "Around \(day)"
    }
    if let start = s.startsAt, let end = s.endsAt {
      var cal = Calendar(identifier: .gregorian)
      cal.timeZone = zone
      let startText = dateTime(start, now: now, lang: lang, zone: zone, locale: locale)
      if cal.isDate(start, inSameDayAs: end) {
        let endClock = Shixu.dateText(end, "HH:mm", timeZone: zone, locale: locale)
        return zh ? "大概是 \(startText)–\(endClock)" : "Around \(startText)–\(endClock)"
      }
      let endText = dateTime(end, now: now, lang: lang, zone: zone, locale: locale)
      return zh ? "大概是 \(startText) 至 \(endText)" : "Around \(startText) – \(endText)"
    }
    if let approx = s.estimatedAt {
      let text = dateTime(approx, now: now, lang: lang, zone: zone, locale: locale)
      return zh ? "大概是 \(text)" : "Around \(text)"
    }
    if let end = s.endsAt {
      let text = dateTime(end, now: now, lang: lang, zone: zone, locale: locale)
      return zh ? "大概是 \(text) 前" : "By around \(text)"
    }
    return zh ? "时间待定" : "Time TBD"
  }

  static func completedText(_ signal: QuotaSignal, now: Date, lang: AppLanguage, zone: TimeZone, locale: Locale) -> String {
    if let when = signal.exactAt ?? signal.publishedAt {
      return dateTime(when, now: now, lang: lang, zone: zone, locale: locale)
    }
    return lang.isChinese ? "已重置" : "Completed"
  }
}

struct QuotaPanel: View {
  let store: ReminderStore
  @State private var expandedHistory: Set<QuotaPlatform> = []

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

  private var latestCheckedAt: Date? {
    QuotaFeed.allCases.compactMap { store.quotaCache[$0.rawValue]?.checkedAt }.max()
  }

  private func isElapsed(_ signal: QuotaSignal) -> Bool {
    let upper = signal.endsAt ?? (signal.startsAt == nil ? (signal.exactAt ?? (signal.dateOnly == true ? signal.estimatedAt?.addingTimeInterval(86400) : signal.estimatedAt)) : nil)
    return upper.map { $0 <= store.now } ?? false
  }

  private func sortTime(_ signal: QuotaSignal) -> Date {
    signal.exactAt ?? signal.estimatedAt ?? signal.startsAt ?? signal.endsAt ?? .distantFuture
  }

  private func recordDate(_ signal: QuotaSignal) -> Date {
    signal.exactAt ?? signal.publishedAt ?? signal.estimatedAt ?? signal.endsAt ?? signal.startsAt ?? .distantPast
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Palette.Spacing.l) {
      HStack(spacing: 8) {
        Text(t("额度重置", "Quota Resets"))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
        Spacer()
        if let updated = latestCheckedAt {
          Text(
            t(
              "更新于 \(QuotaDisplay.syncClock(updated, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale))",
              "Updated \(QuotaDisplay.syncClock(updated, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale))"
            )
          )
          .font(.system(size: 10.5))
          .foregroundStyle(.tertiary)
          .monospacedDigit()
        }
        Button(store.quotaLoading ? t("刷新中…", "Refreshing…") : t("刷新", "Refresh")) {
          Task { await store.refreshQuotaFeeds(force: true) }
        }
        .buttonStyle(QuietButton())
        .disabled(store.quotaLoading)
      }
      .padding(.horizontal, Palette.Spacing.xs)

      ForEach(QuotaPlatform.allCases, id: \.rawValue) { platform in
        platformCard(platform)
      }
    }
  }

  private func platformCard(_ platform: QuotaPlatform) -> some View {
    let feed: QuotaFeed = platform == .codex ? .codex : .agyStatus
    let snapshot = store.quotaCache[feed.rawValue]
    let signals = snapshot?.signals ?? []
    let issue = store.quotaIssues[feed.rawValue]

    let scheduledNext = signals
      .filter { $0.kind == .scheduled && $0.scope != .credit && !isElapsed($0) }
      .sorted { sortTime($0) < sortTime($1) }
      .first
    let forecastNext = signals
      .filter { $0.kind == .forecast && !isElapsed($0) }
      .sorted { sortTime($0) < sortTime($1) }
      .first
    let upcoming = scheduledNext ?? forecastNext

    let completedAll = signals
      .filter { $0.kind == .completed }
      .sorted { recordDate($0) > recordDate($1) }
    let lastReset = completedAll.first
    let earlierResets = Array(completedAll.dropFirst())
    let isHistoryExpanded = expandedHistory.contains(platform)

    let creditUpcoming = signals
      .filter { $0.scope == .credit && $0.kind == .scheduled && !isElapsed($0) }
      .sorted { sortTime($0) < sortTime($1) }
      .first

    let isExactUpcoming = upcoming?.exactAt != nil && upcoming?.startsAt == nil && upcoming?.endsAt == nil
    let upcomingDisplay = QuotaDisplay.upcomingText(
      upcoming,
      loading: store.quotaLoading,
      hasSnapshot: snapshot != nil,
      now: store.now,
      lang: store.lang,
      zone: store.displayTimeZone,
      locale: store.displayLocale
    )

    return VStack(alignment: .leading, spacing: Palette.Spacing.m) {
      // Card Header: Platform
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(platform == .codex ? "Codex" : "Antigravity")
          .font(.system(size: 14, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 6)
        if issue != nil {
          Text(t("同步失败", "Sync failed"))
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(Palette.warning)
        }
      }

      // Next Reset
      VStack(alignment: .leading, spacing: 3) {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
          Text(t("下次重置", "Next reset"))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
          if let upcoming, let models = modelSummary(upcoming) {
            Text("· \(models)")
              .font(.system(size: 11))
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }

        Text(upcomingDisplay)
          .font(.system(size: 13, weight: upcoming == nil ? .medium : .semibold, design: .rounded))
          .monospacedDigit()
          .foregroundStyle(
            upcoming == nil
              ? AnyShapeStyle(.secondary)
              : (isExactUpcoming ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.primary))
          )
          .fixedSize(horizontal: false, vertical: true)
      }

      // Previous Reset & Collapsible History
      if let lastReset {
        Divider().opacity(0.45)

        VStack(alignment: .leading, spacing: 6) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(t("上次重置", "Last reset"))
              .font(.system(size: 11.5))
              .foregroundStyle(.secondary)
            Text(QuotaDisplay.completedText(lastReset, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale))
              .font(.system(size: 12, weight: .medium, design: .rounded))
              .monospacedDigit()
            if lastReset.scope == .credit {
              PlanBadge(text: t("重置券", "Credit"))
            }
            if let models = modelSummary(lastReset) {
              Text("· \(models)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
          }

          if !earlierResets.isEmpty {
            Button {
              withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                if isHistoryExpanded {
                  expandedHistory.remove(platform)
                } else {
                  expandedHistory.insert(platform)
                }
              }
            } label: {
              HStack(spacing: 5) {
                Image(systemName: "chevron.right")
                  .font(.system(size: 9, weight: .semibold))
                  .foregroundStyle(.tertiary)
                  .rotationEffect(.degrees(isHistoryExpanded ? 90 : 0))
                Text(t("更早记录", "Earlier resets"))
                  .font(.system(size: 11, weight: .medium))
                  .foregroundStyle(.secondary)
                Text("\(earlierResets.count)")
                  .font(.system(size: 10.5, weight: .medium, design: .rounded))
                  .monospacedDigit()
                  .foregroundStyle(.tertiary)
                Spacer()
              }
              .padding(.vertical, 2)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
              t(
                "更早记录，\(isHistoryExpanded ? "收起" : "展开")，共 \(earlierResets.count) 次",
                "Earlier resets, \(isHistoryExpanded ? "collapse" : "expand"), \(earlierResets.count) entries"
              )
            )

            if isHistoryExpanded {
              VStack(alignment: .leading, spacing: 5) {
                ForEach(earlierResets, id: \.id) { item in
                  HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(QuotaDisplay.completedText(item, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale))
                      .font(.system(size: 11.5, weight: .regular, design: .rounded))
                      .monospacedDigit()
                      .foregroundStyle(.secondary)
                    if item.scope == .credit {
                      PlanBadge(text: t("重置券", "Credit"))
                    }
                    if let models = modelSummary(item) {
                      Text("· \(models)")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                  }
                }
              }
              .padding(.leading, 14)
              .padding(.top, 1)
            }
          }
        }
      }

      // Optional upcoming banked reset credit
      if let creditUpcoming {
        Divider().opacity(0.45)

        HStack(alignment: .firstTextBaseline, spacing: 6) {
          PlanBadge(text: t("重置券", "Credit"))
          Text(
            QuotaDisplay.upcomingText(creditUpcoming, loading: false, hasSnapshot: true, now: store.now, lang: store.lang, zone: store.displayTimeZone, locale: store.displayLocale)
          )
          .font(.system(size: 12, weight: .medium, design: .rounded))
          .monospacedDigit()
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, Palette.Spacing.xl)
    .padding(.vertical, Palette.Spacing.l)
    .cardSurface()
  }
}
