import Foundation

// The optional RELEASE_FIXTURE directory contains latest.json and its matching
// official DMG. Exercise replacement only with disposable copies, never launch.
@main @MainActor private enum ReleaseIntegration {
  static func main() async throws {
    func check(_ good: Bool, _ name: String) throws {
      guard good else { throw AppError.invalid(name) }
      print("PASS \(name)")
    }
    let repo = DeadLineRelease.repository
    let tag = "v1.10.0"
    let file = "DeadLine-1.10.0-macOS.dmg"
    let url = "\(repo)/releases/tag/\(tag)"
    let raw = """
    {"tag_name":"\(tag)","html_url":"\(url)","draft":false,"prerelease":false,
     "assets":[{"name":"\(file)","browser_download_url":"\(repo)/releases/download/\(tag)/\(file)",
        "digest":"sha256:\(String(repeating: "0", count: 64))","state":"uploaded","size":200}]}
    """
    func parse(_ text: String) throws -> DeadLineRelease {
      try JSONDecoder().decode(DeadLineRelease.self, from: Data(text.utf8))
    }
    func status(_ text: String) -> ReminderStore.UpdateCheckState {
      ReminderStore.releaseStatus(200, Data(text.utf8), current: "1.9.9")
    }
    try check(status(raw) == .available(tag: tag, url: URL(string: url)!) && (try parse(raw)).package != nil, "newer stable release")
    try check(status(raw.replacingOccurrences(of: "false", with: "true")) == .noRelease, "ignore draft and prerelease")
    try check(status(raw.replacingOccurrences(of: repo, with: "https://github.com/another/repo")) == .failed, "reject other repository")
    try check(status(raw.replacingOccurrences(of: tag, with: "v1.10.0-beta")) == .failed, "reject beta tags")
    for (from,to) in [("sha256:", "sha1:"), ("uploaded","open"), ("/download/","/another/"), ("200}", "0}")] {
      try check(try parse(raw.replacingOccurrences(of: from, with: to)).package == nil, "no automatic install for \(to)")
    }
    let env = ProcessInfo.processInfo.environment
    guard let directory = env["RELEASE_FIXTURE"] else { return }
    let base = URL(fileURLWithPath: directory)
    let fm = FileManager.default
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: temp) }
    let release = try parse(String(contentsOf: base.appendingPathComponent("latest.json"), encoding: .utf8))
    guard let asset = release.package else { throw AppError.invalid("missing package") }
    let image = temp.appendingPathComponent("test.dmg")
    try fm.copyItem(at: base.appendingPathComponent(asset.name), to: image)
    let app = temp.appendingPathComponent("DeadLine.app")
    try fm.createDirectory(at: app, withIntermediateDirectories: false)
    let marker = app.appendingPathComponent("old")
    try Data([1]).write(to: marker)
    try check((try? release.prepare(dmg: image, for: app, current: release.version)) == nil, "reject same version")
    let staged = try release.prepare(dmg: image, for: app, current: "0.0.0")
    try check(fm.fileExists(atPath: marker.path), "verified DMG and bundle without touching installed files")
    var attempted = false
    do {
      try await DeadLineRelease.replace(installed: app, staged: staged) {
        attempted = true
        throw CocoaError(.executableLoad)
      }
    } catch {}
    try check(attempted && fm.fileExists(atPath: marker.path), "restore previous bundle after launch failure")
    let another = temp.appendingPathComponent("second")
    try fm.createDirectory(at: another, withIntermediateDirectories: false)
    let second = another.appendingPathComponent("test.dmg")
    try fm.copyItem(at: image, to: second)
    let valid = try release.prepare(dmg: second, for: app, current: "0.0.0")
    try await DeadLineRelease.replace(installed: app, staged: valid) { try release.validateBundle(app) }
    try check(!fm.fileExists(atPath: marker.path), "replace disposable bundle")
    var corrupt = try Data(contentsOf: image)
    corrupt[0] ^= 1
    try corrupt.write(to: image)
    try check((try? release.verifyDiskImage(image)) == nil, "reject tampered DMG")
  }
}
