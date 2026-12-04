import Foundation

public enum RenewalCycle: String, Codable, CaseIterable, Identifiable {
  case monthly, quarterly, yearly, custom
  public var id: String { rawValue }
  public var title: String {
    switch self {
    case .monthly: return "每月"
    case .quarterly: return "每季度"
    case .yearly: return "每年"
    case .custom: return "自定义天数"
    }
  }
  func title(lang: AppLanguage) -> String {
    switch self {
    case .monthly: return lang.isChinese ? "每月" : "Monthly"
    case .quarterly: return lang.isChinese ? "每季度" : "Quarterly"
    case .yearly: return lang.isChinese ? "每年" : "Yearly"
    case .custom: return lang.isChinese ? "自定义天数" : "Custom"
    }
  }
}
public enum SubscriptionReminderSchedule: Equatable {
  case monthly(day: Int, next: Date)
  case dates([Date])
}

public struct Subscription: Codable, Identifiable, Hashable {
  public var id = UUID()
  public var name = ""
  public var details = ""
  public var amount: Decimal = 0
  public var currency = "CNY"
  public var cycle = RenewalCycle.monthly
  public var customDays = 30
  public var nextRenewal = Date()
  public var autoRenew = true
  public var status = "active"
  public var notes = ""
  public var timeZone = TimeZone.current.identifier
  public var anchorDay = 0
  public var anchorMonth = 0
  public init() {}
  public static func normalizedToMinute(_ date: Date, in zone: TimeZone = .autoupdatingCurrent) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    parts.second = 0
    return calendar.date(from: parts) ?? date
  }
  public func timeRemaining(at now: Date = Date()) -> TimeInterval {
    nextRenewal.timeIntervalSince(now)
  }
  public func daysUntilRenewal(at now: Date = Date()) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: timeZone) ?? .current
    return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: nextRenewal)).day ?? 0
  }
  public func needsRenewalDecision(at now: Date = Date()) -> Bool {
    status == "active" && nextRenewal <= now
  }
  public func recordingRenewal(_ renewed: Bool) throws -> Subscription {
    if renewed { var copy = try advanced(); copy.status = "active"; return copy }
    var copy = self; copy.status = "expired"; return copy
  }
  public var monthlyCost: Decimal {
    switch cycle {
    case .monthly: return amount
    case .quarterly: return amount / 3
    case .yearly: return amount / 12
    case .custom: return amount * Decimal(365.2425) / Decimal(max(1, customDays)) / 12
    }
  }
  public func advanced() throws -> Subscription {
    try advanced(months: nil)
  }
  private func advanced(months override: Int?) throws -> Subscription {
    guard let zone = TimeZone(identifier: timeZone), customDays > 0 else {
      throw AppError.invalid("时区或周期无效")
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    var copy = self
    let source = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: nextRenewal)
    if copy.anchorDay == 0 { copy.anchorDay = source.day! }
    if copy.anchorMonth == 0 { copy.anchorMonth = source.month! }
    if cycle == .custom {
      guard let next = calendar.date(byAdding: .day, value: customDays, to: nextRenewal) else {
        throw AppError.invalid("无法计算下次续费")
      }
      copy.nextRenewal = Self.normalizedToMinute(next, in: zone)
    } else {
      let months = override ?? (cycle == .monthly ? 1 : (cycle == .quarterly ? 3 : 12))
      let start = calendar.date(
        from: DateComponents(year: source.year, month: source.month, day: 1, hour: 12))!
      let target = calendar.date(byAdding: .month, value: months, to: start)!
      var targetParts = calendar.dateComponents([.year, .month], from: target)
      targetParts.day = min(
        copy.anchorDay, calendar.range(of: .day, in: .month, for: target)!.count)
      targetParts.hour = source.hour
      targetParts.minute = source.minute
      targetParts.second = 0
      guard let date = calendar.date(from: targetParts) else {
        throw AppError.invalid("无法计算续费日期")
      }
      copy.nextRenewal = date
    }
    return copy
  }
  public func reminderDate(leadMinutes: Int = 1440) throws -> Date {
    guard TimeZone(identifier: timeZone) != nil else {
      throw AppError.invalid("无效时区 \(timeZone)")
    }
    return nextRenewal.addingTimeInterval(-TimeInterval(max(1, leadMinutes)) * 60)
  }
  public static func monthlyTotals(_ subscriptions: [Subscription]) -> [String: Decimal] {
    subscriptions.filter { $0.status == "active" }.reduce(into: [:]) {
      $0[$1.currency, default: 0] += $1.monthlyCost
    }
  }

  public func reminderSchedule(after now: Date) throws -> SubscriptionReminderSchedule {
    guard status == "active" else { return .dates([]) }
    let first = try reminderDate()
    guard autoRenew, cycle == .monthly else { return .dates(first > now ? [first] : []) }
    var calendar = Calendar(identifier: .gregorian)
    guard let zone = TimeZone(identifier: timeZone) else { throw AppError.invalid("提醒时区无效") }
    calendar.timeZone = zone
    let anchor = anchorDay == 0 ? calendar.component(.day, from: nextRenewal) : anchorDay
    guard (1...31).contains(anchor),
      let startMonth = calendar.dateInterval(of: .month, for: nextRenewal)?.start,
      let thisMonth = calendar.dateInterval(of: .month, for: now)?.start
    else { throw AppError.invalid("续费日期无效") }
    let elapsed = calendar.dateComponents([.month], from: startMonth, to: thisMonth).month ?? 0
    var bill = elapsed > 0 ? try advanced(months: elapsed) : self
    var next = try bill.reminderDate()
    while next <= now {
      bill = try bill.advanced()
      next = try bill.reminderDate()
    }
    // A single native repeating trigger covers all months only if its day is stable
    // and its first firing agrees with the actual start of this subscription.
    if (2...28).contains(anchor) {
      let parts = calendar.dateComponents([.hour, .minute], from: next)
      let match = DateComponents(day: anchor - 1, hour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0)
      if calendar.nextDate(after: now, matching: match, matchingPolicy: .strict) == next {
        return .monthly(day: anchor - 1, next: next)
      }
    }
    var dates = [next]
    for _ in 1..<12 {
      bill = try bill.advanced()
      dates.append(try bill.reminderDate())
    }
    return .dates(dates)
  }
}
