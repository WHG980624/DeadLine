import Foundation
import Observation

/// The bar is a preference, independent from each site's login and history.
/// An explicitly saved empty bar must stay empty even if a session is retained.
@MainActor @Observable final class SubmissionBar {
  private struct Selection: Codable, Equatable {
    var order: [ReviewPlatform]
    var selected: ReviewPlatform?
    var valid: Bool {
      Set(order).count == order.count && (selected.map(order.contains) ?? order.isEmpty)
    }
  }

  private let file: URL
  private var layout = Selection(order: [])
  private(set) var blocked = false
  private(set) var saveFailed = false
  var order: [ReviewPlatform] { layout.order }
  var selected: ReviewPlatform? { layout.selected }
  var available: [ReviewPlatform] { ReviewPlatform.allCases.filter { !order.contains($0) } }

  // Leave the first two choices in place when switching from the overflow menu.
  var visible: [ReviewPlatform] {
    var result = Array(order.prefix(3))
    if let selected, !result.contains(selected), result.count == 3 { result[2] = selected }
    return result
  }
  var overflow: [ReviewPlatform] {
    let shown = visible
    return order.filter { !shown.contains($0) }
  }

  init(root: URL, connected: [ReviewPlatform]) {
    file = root.appendingPathComponent("submission-bar.json")
    if !FileManager.default.fileExists(atPath: file.path) {
      // Migrate existing connections in their previous display order.
      let prior = ReviewPlatform.allCases.filter(connected.contains)
      if !prior.isEmpty {
        let initial = Selection(order: prior, selected: prior.first)
        if !save(initial) { layout = initial }
      }
      return
    }
    do {
      let saved = try JSONDecoder().decode(Selection.self, from: Data(contentsOf: file))
      guard saved.valid else { throw OpenReviewIssue.storage }
      layout = saved
    } catch {
      // Never reactivate removed services or replace an unreadable preference.
      blocked = true
    }
  }

  private func save(_ next: Selection) -> Bool {
    guard !blocked, next.valid else { return false }
    if next == layout { return true }
    do {
      try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(next).write(to: file, options: .atomic)
      layout = next
      saveFailed = false
      return true
    } catch {
      saveFailed = true
      return false
    }
  }

  @discardableResult func add(_ platform: ReviewPlatform) -> Bool {
    var next = layout
    if !next.order.contains(platform) { next.order.append(platform) }
    next.selected = platform
    return save(next)
  }

  @discardableResult func select(_ platform: ReviewPlatform) -> Bool {
    guard order.contains(platform) else { return false }
    return save(Selection(order: order, selected: platform))
  }

  @discardableResult func moveFirst(_ platform: ReviewPlatform) -> Bool {
    guard order.contains(platform) else { return false }
    return save(Selection(order: [platform] + order.filter { $0 != platform }, selected: platform))
  }

  @discardableResult func remove(_ platform: ReviewPlatform) -> Bool {
    guard order.contains(platform) else { return false }
    let rest = order.filter { $0 != platform }
    return save(Selection(order: rest, selected: selected == platform ? rest.first : selected))
  }
}
