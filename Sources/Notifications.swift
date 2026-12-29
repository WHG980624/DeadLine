import Foundation
import UserNotifications

struct ReminderEvent: Equatable {
  let id: String
  let title: String
  let body: String
  let deadline: Date
  let section: Int
  var announcement: String? = nil
  var reviewRoute: UUID? = nil
  var coveredDeadline: String? = nil
  var reviewPlatform: ReviewPlatform? = nil
}

struct ReminderLedger: Codable, Equatable {
  var pendingAnnouncements: Set<String> = []
  var sent: [String: Date] = [:]

  mutating func record(_ event: ReminderEvent, now: Date) {
    if let announcement = event.announcement { pendingAnnouncements.remove(announcement) }
    let oldest = now.addingTimeInterval(-30 * 86400)
    sent = sent.filter { $0.value > oldest }
    sent[event.id] = event.deadline
  }
}

enum ReminderPlanner {
  static let paperDays = [30, 7, 1]
  static let subscriptionLeadOptions = [1440, 60, 15]
  static let defaultSubscriptionLeadMinutes = [1440, 60]
  private static let day: TimeInterval = 86400

  static func subscriptionLeadLabel(_ minutes: Int, lang: AppLanguage) -> String {
    switch minutes {
    case 1440: return lang.isChinese ? "1 天" : "1d"
    case 60: return lang.isChinese ? "1 小时" : "1h"
    default: return lang.isChinese ? "\(minutes) 分钟" : "\(minutes)m"
    }
  }

  static func subscriptionRemainingText(_ remaining: TimeInterval, lang: AppLanguage) -> String {
    let totalMinutes = max(1, Int(ceil(remaining / 60)))
    if totalMinutes < 60 {
      return lang.isChinese ? "\(totalMinutes) 分钟" : "\(totalMinutes) min"
    }
    if totalMinutes == 60 {
      return lang.isChinese ? "1 小时" : "1 hour"
    }
    if totalMinutes >= 1440 {
      let days = max(1, Int(ceil(remaining / day)))
      return lang.isChinese ? "\(days) 天" : (days == 1 ? "1 day" : "\(days) days")
    }
    let hours = totalMinutes / 60
    let mins = totalMinutes % 60
    if mins == 0 {
      return lang.isChinese ? "\(hours) 小时" : "\(hours) \(hours == 1 ? "hour" : "hours")"
    }
    if hours < 6 {
      return lang.isChinese ? "\(hours) 小时 \(mins) 分钟" : "\(hours)h \(mins)m"
    }
    return lang.isChinese ? "\(hours) 小时" : "\(hours) hours"
  }

  static func firstPublication(_ old: Shixu.Catalog, _ updated: Shixu.Catalog, now: Date) -> Set<String> {
    let known = Set(old.conferences.filter { !$0.milestones.isEmpty || $0.closed == true }.map(\.id))
    return Set(updated.conferences.filter { c in
      !known.contains(c.id) && c.milestones.contains { $0.date.map { $0 > now } ?? false }
    }.map(\.id))
  }

  static func ready(_ data: ReminderData, now: Date, awake: Bool) -> [ReminderEvent] {
    guard awake else { return [] }
    let lang = data.resolvedLanguage
    let tzPref = data.effectiveTimeZonePreference
    let displayZone = tzPref.timeZone
    let tzLabel = tzPref.footerLabel(in: lang)
    let locale = lang.isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US_POSIX")
    let dateFmt = lang.isChinese ? "M月d日 HH:mm" : "MMM d, HH:mm"
    let ledger = data.reminderLedger ?? ReminderLedger()
    let thresholds = Set(data.reminderDays).intersection(paperDays).sorted()
    var events: [ReminderEvent] = []

    if data.conferenceEnabled {
      for conference in data.catalog.conferences where !data.muted.contains(conference.id) {
        let milestones = conference.milestones.compactMap { milestone in
          milestone.date.flatMap { $0 > now ? (milestone, $0) : nil }
        }
        let stages = Shixu.resolvedSubmissionStages(conference)
        let abstractID = stages.first { $0.id == "abstract" }?.milestoneID
        let paperID = stages.first { $0.id == "paper" }?.milestoneID
        let supplementID = stages.first { $0.id == "supplement" }?.milestoneID
        let name = conference.displayName
        if ledger.pendingAnnouncements.contains(conference.id),
           let next = milestones.min(by: { $0.1 < $1.1 }) {
          let id = "shixu-awake-publication.\(conference.id)"
          if ledger.sent[id] == nil {
            let formatted = Shixu.dateText(next.1, dateFmt, timeZone: displayZone, locale: locale)
            let stageTitle = L10n.milestoneTitle(next.0.title, lang: lang)
            events.append(.init(
              id: id,
              title: lang.isChinese ? "\(name) 投稿时间公布了" : "\(name) deadline announced",
              body: "\(stageTitle) · \(tzLabel) \(formatted)",
              deadline: next.1, section: 0, announcement: conference.id))
            // The new-date notice covers this meeting for the current check.
            continue
          }
        }

        for (milestone, due) in milestones {
          let remaining = due.timeIntervalSince(now)
          let isPaper = milestone.id == paperID
          let isAbstract = !isPaper && milestone.id == abstractID
          let windows = (isPaper || isAbstract) ? thresholds : [1]
          guard let window = windows.first(where: { remaining <= Double($0) * day }) else { continue }
          let id = "shixu-awake-deadline.\(milestone.id).\(window).\(Int(due.timeIntervalSince1970))"
          guard ledger.sent[id] == nil else { continue }
          let daysLeft = max(1, Int(ceil(remaining / day)))
          let title: String
          if isPaper {
            if lang.isChinese {
              title = window == 1 ? "\(name) 即将截稿！" : "\(name) 还有 \(daysLeft) 天截稿"
            } else {
              let unit = daysLeft == 1 ? "day" : "days"
              title = window == 1 ? "\(name) paper due soon!" : "\(name) paper due in \(daysLeft) \(unit)"
            }
          } else if isAbstract {
            let mTitle = L10n.milestoneTitle(milestone.title, lang: lang)
            if lang.isChinese {
              title = window == 1 ? "\(name) \(mTitle)即将截止！" : "\(name) \(mTitle)还有 \(daysLeft) 天"
            } else {
              let unit = daysLeft == 1 ? "day" : "days"
              title = window == 1 ? "\(name) \(mTitle) due soon!" : "\(name) \(mTitle) due in \(daysLeft) \(unit)"
            }
          } else if milestone.id == supplementID {
            title = lang.isChinese ? "\(name) 补充材料即将截稿！" : "\(name) supplement due soon!"
          } else {
            let mTitle = L10n.milestoneTitle(milestone.title, lang: lang)
            title = lang.isChinese ? "\(name) \(mTitle)即将截止" : "\(name) \(mTitle) due soon"
          }
          let formatted = Shixu.dateText(due, dateFmt, timeZone: displayZone, locale: locale)
          let stageTitle = L10n.milestoneTitle(milestone.title, lang: lang)
          events.append(.init(id: id, title: title, body: "\(stageTitle) · \(tzLabel) \(formatted)",
            deadline: due, section: 0))
        }
      }
    }

    let subThresholds = Set(data.effectiveSubscriptionLeadMinutes)
      .intersection(subscriptionLeadOptions)
      .sorted()
    if data.subscriptionEnabled && !subThresholds.isEmpty {
      for item in data.subscriptions where item.status == "active" {
        let due = item.nextRenewal
        let remaining = due.timeIntervalSince(now)
        guard remaining > 0 else { continue }
        guard let window = subThresholds.first(where: { remaining <= Double($0) * 60 }) else { continue }
        let id = "shixu-awake-subscription.\(item.id.uuidString).\(window).\(Int(due.timeIntervalSince1970))"
        guard ledger.sent[id] == nil else { continue }
        let subZone = data.timeZone(for: item)
        let formatted = Shixu.dateText(due, dateFmt, timeZone: subZone, locale: locale)
        let remainText = Self.subscriptionRemainingText(remaining, lang: lang)
        let title: String
        if lang.isChinese {
          title = window <= 60 ? "\(item.name) 还有 \(remainText)到期！" : "\(item.name) 还有 \(remainText)到期"
        } else {
          title = window <= 60 ? "\(item.name) due in \(remainText)!" : "\(item.name) renews in \(remainText)"
        }
        let body = lang.isChinese
          ? "\(formatted) 到期 · 到期后可在 DeadLine 中确认是否续费。"
          : "Due \(formatted) · Confirm renewal in DeadLine once due."
        events.append(.init(id: id, title: title, body: body, deadline: due, section: 1))
      }
    }
    return events.sorted { $0.deadline == $1.deadline ? $0.id < $1.id : $0.deadline < $1.deadline }
  }
}

enum ReminderNotifications {
  static let center = UNUserNotificationCenter.current()

  static func request(for event: ReminderEvent) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    content.title = event.title; content.body = event.body; content.sound = .default
    content.userInfo = ["section": event.section]
    if let route = event.reviewRoute { content.userInfo["submission"] = route.uuidString }
    if let platform = event.reviewPlatform { content.userInfo["reviewPlatform"] = platform.rawValue }
    return UNNotificationRequest(identifier: event.id, content: content, trigger: nil)
  }

  static func deliver(_ event: ReminderEvent) async throws {
    try await center.add(request(for: event))
  }

  static func removeLegacySchedules() async {
    let ids = await center.pendingNotificationRequests().map(\.identifier).filter {
      $0.hasPrefix("shixu-conference-") || $0.hasPrefix("shixu-subscription-")
    }
    if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
  }

  static func authorized(requestPermission: Bool) async throws -> Bool {
    var settings = await center.notificationSettings()
    if requestPermission && settings.authorizationStatus == .notDetermined {
      _ = try await center.requestAuthorization(options: [.alert, .sound])
      settings = await center.notificationSettings()
    }
    return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
  }
  static func status() async -> [String: Any] {
    let settings = await center.notificationSettings()
    let rows = await center.pendingNotificationRequests().map { request in
      ["id": request.identifier, "title": request.content.title,
       "fire": (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate().map { ISO8601DateFormatter().string(from: $0) } ?? ""]
    }
    return ["authorized": settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional,
      "bannersEnabled": settings.alertSetting == .enabled && settings.alertStyle != .none,"requests":rows]
  }
}
