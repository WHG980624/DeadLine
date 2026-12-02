import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
  case system
  case zhHans = "zh-Hans"
  case en

  var id: String { rawValue }

  var resolved: AppLanguage {
    if self != .system { return self }
    let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
    return preferred.hasPrefix("zh") ? .zhHans : .en
  }

  var isChinese: Bool { resolved == .zhHans }

  func label(in ui: AppLanguage) -> String {
    switch self {
    case .system: return ui.isChinese ? "跟随系统" : "System"
    case .zhHans: return "简体中文"
    case .en: return "English"
    }
  }
}

enum TimeZonePreference: String, Codable, CaseIterable, Identifiable {
  case system
  case beijing

  var id: String { rawValue }

  var timeZone: TimeZone {
    switch self {
    case .system: return .autoupdatingCurrent
    case .beijing: return Shixu.beijing
    }
  }

  func label(in ui: AppLanguage) -> String {
    switch self {
    case .system: return ui.isChinese ? "系统时区" : "Local"
    case .beijing: return ui.isChinese ? "北京时间" : "Beijing (UTC+8)"
    }
  }

  func footerLabel(in ui: AppLanguage) -> String {
    let tz = timeZone
    if tz.identifier == "Asia/Shanghai" || self == .beijing {
      return ui.isChinese ? "北京时间" : "UTC+8"
    }
    return tz.abbreviation() ?? tz.identifier
  }
}

enum L10n {
  static func text(_ zh: String, _ en: String, lang: AppLanguage) -> String {
    lang.isChinese ? zh : en
  }

  static func stageLabel(_ id: String, fallback: String, lang: AppLanguage) -> String {
    guard !lang.isChinese else { return fallback }
    switch id {
    case "abstract": return "Abstract / Reg."
    case "paper": return "Full Paper"
    case "supplement": return "Supplement"
    default: return milestoneTitle(fallback, lang: lang)
    }
  }

  static func milestoneTitle(_ raw: String, lang: AppLanguage) -> String {
    guard !lang.isChinese else { return raw }
    switch raw {
    case "摘要 / 论文注册", "摘要 / 注册", "摘要注册": return "Abstract / Reg."
    case "摘要截稿", "摘要": return "Abstract"
    case "全文截稿", "全文": return "Full Paper"
    case "补充材料": return "Supplement"
    case "个人任务": return "Personal"
    default: return raw
    }
  }

  static func stageNote(_ raw: String, lang: AppLanguage) -> String {
    guard !lang.isChinese else { return raw }
    switch raw {
    case "未公布独立截止时间": return "No separate deadline announced"
    case "与全文同截止": return "Same as full-paper deadline"
    case "待公布": return "TBA"
    default: return raw
    }
  }

  static func fieldTitle(_ raw: String, lang: AppLanguage) -> String {
    guard !lang.isChinese else { return raw }
    switch raw {
    case "人工智能": return "AI"
    case "计算机视觉": return "Computer Vision"
    case "机器学习": return "Machine Learning"
    case "体系结构": return "Architecture"
    case "计算机网络": return "Networking"
    case "网络与安全": return "Security"
    case "软件工程": return "Software Eng."
    case "数据库 / 挖掘": return "Data Mining / DB"
    case "计算理论": return "Theory"
    case "图形 / 多媒体": return "Graphics / MM"
    case "人机交互": return "HCI"
    case "交叉 / 综合": return "Interdisciplinary"
    default: return raw
    }
  }

  static func statusTitle(_ status: String, lang: AppLanguage) -> String {
    switch status {
    case "active": return lang.isChinese ? "生效中" : "Active"
    case "expired": return lang.isChinese ? "已过期" : "Expired"
    case "paused": return lang.isChinese ? "已暂停" : "Paused"
    case "cancelled": return lang.isChinese ? "已取消" : "Cancelled"
    default: return status
    }
  }
}
