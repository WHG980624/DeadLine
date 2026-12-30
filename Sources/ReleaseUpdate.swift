import AppKit
import CryptoKit

// Only a user-initiated check reads release metadata. Never accept a mirror,
// an arbitrary URL from the UI, or an asset without GitHub's SHA-256 digest.
struct DeadLineRelease: Decodable {
  static let repository = "https://github.com/WHG980624/DeadLine"
  static let endpoint = URL(string: "https://api.github.com/repos/WHG980624/DeadLine/releases/latest")!
  let tag_name, html_url: String
  let draft, prerelease: Bool?
  let assets: [Asset]?

  struct Asset: Decodable, Sendable {
    let name, browser_download_url: String
    let digest, state: String?
    let size: Int
  }

  var version: String { String(tag_name.dropFirst()) }
  var page: URL? {
    guard draft != true, prerelease != true,
          tag_name.range(of: #"^v(0|[1-9][0-9]{0,7})\.(0|[1-9][0-9]{0,7})\.(0|[1-9][0-9]{0,7})$"#, options: .regularExpression) != nil,
          html_url == "\(Self.repository)/releases/tag/\(tag_name)" else { return nil }
    return URL(string: html_url)
  }

  var package: Asset? {
    let file = "DeadLine-\(version)-macOS.dmg"
    guard page != nil, let matches = assets?.filter({ $0.name == file }), matches.count == 1,
          let asset = matches.first, asset.state == "uploaded", (1...268_435_456).contains(asset.size),
          asset.browser_download_url == "\(Self.repository)/releases/download/\(tag_name)/\(file)",
          asset.digest?.range(of: #"^sha256:[a-f0-9]{64}$"#, options: .regularExpression) != nil else { return nil }
    return asset
  }

  static func request(_ url: URL, current: String, timeout: TimeInterval) -> URLRequest {
    var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    r.httpShouldHandleCookies = false
    r.setValue("DeadLine/\(current)", forHTTPHeaderField: "User-Agent")
    return r
  }

  static func latest(current: String) async throws -> (Int?, Data) {
    var r = request(endpoint, current: current, timeout: 15)
    r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(for: r, delegate: ReleaseTransfer(limit: 2_000_000, asset: false))
    guard response.url == endpoint, data.count <= 2_000_000 else { throw URLError(.badServerResponse) }
    return ((response as? HTTPURLResponse)?.statusCode, data)
  }

  func download(current: String, to path: URL) async throws {
    guard let asset = package, ReminderStore.isVersion(tag_name, newerThan: current),
          let url = URL(string: asset.browser_download_url) else { throw URLError(.badURL) }
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (file, response) = try await session.download(for: Self.request(url, current: current, timeout: 120),
                                                      delegate: ReleaseTransfer(limit: asset.size, asset: true))
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    try FileManager.default.moveItem(at: file, to: path)
  }

  func verifyDiskImage(_ dmg: URL) throws {
    guard let asset = package, try dmg.resourceValues(forKeys: [.fileSizeKey]).fileSize == asset.size else {
      throw URLError(.badServerResponse)
    }
    let hash = SHA256.hash(data: try Data(contentsOf: dmg, options: .mappedIfSafe))
    let text = hash.map { String(format: "%02x", $0) }.joined()
    guard asset.digest == "sha256:" + text else { throw URLError(.cannotDecodeContentData) }
  }

  // Prepare a sibling on the same volume. A failed check leaves the running
  // bundle and all application support data untouched.
  func prepare(dmg: URL, for installed: URL, current: String) throws -> URL {
    guard ReminderStore.isVersion(tag_name, newerThan: current), installed.pathExtension == "app",
          FileManager.default.isWritableFile(atPath: installed.deletingLastPathComponent().path) else {
      throw CocoaError(.fileWriteNoPermission)
    }
    try verifyDiskImage(dmg)
    let fm = FileManager.default
    let mount = dmg.deletingLastPathComponent().appendingPathComponent("volume", isDirectory: true)
    try fm.createDirectory(at: mount, withIntermediateDirectories: false)
    try Self.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path, dmg.path])
    defer { try? Self.run("/usr/bin/hdiutil", ["detach", mount.path]) }
    let source = mount.appendingPathComponent("DeadLine.app")
    let replacement = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: installed, create: true)
    let staged = replacement.appendingPathComponent("DeadLine.app")
    do {
      guard !(try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink ?? true) else { throw CocoaError(.fileReadCorruptFile) }
      try fm.copyItem(at: source, to: staged)
      try validateBundle(staged)
      // Run the release's offline checks on disposable data before swapping.
      try Self.run(staged.appendingPathComponent("Contents/MacOS/DeadLine").path, ["--self-test"])
      return staged
    } catch {
      try? fm.removeItem(at: replacement)
      throw error
    }
  }

  func validateBundle(_ app: URL) throws {
    // Our release bundle contains only regular files and directories.
    let fm = FileManager.default
    guard let contents = fm.enumerator(at: app, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    for case let item as URL in contents {
      if try item.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != false {
        throw CocoaError(.fileReadCorruptFile)
      }
    }
    let plist = app.appendingPathComponent("Contents/Info.plist")
    guard let info = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as? [String: Any],
          info["CFBundleIdentifier"] as? String == "local.shixu.deadlines",
          info["CFBundleShortVersionString"] as? String == version,
          info["CFBundleExecutable"] as? String == "DeadLine", info["CFBundlePackageType"] as? String == "APPL",
          FileManager.default.isExecutableFile(atPath: app.appendingPathComponent("Contents/MacOS/DeadLine").path)
    else { throw CocoaError(.fileReadCorruptFile) }
    try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
  }

  static func run(_ exe: String, _ arguments: [String]) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: exe)
    task.arguments = arguments
    task.standardOutput = FileHandle.nullDevice
    task.standardError = FileHandle.nullDevice
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
  }

  static func swap(_ app: URL, _ staged: URL) throws {
    guard renamex_np(app.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}

private final class ReleaseTransfer: NSObject, URLSessionDownloadDelegate {
  let limit: Int
  let asset: Bool
  init(limit: Int, asset: Bool) { self.limit = limit; self.asset = asset }
  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
    guard asset, let url = request.url, url.scheme == "https", url.user == nil, url.password == nil,
          url.port == nil || url.port == 443,
          ["release-assets.githubusercontent.com", "objects.githubusercontent.com"].contains(url.host)
    else { completionHandler(nil); return }
    completionHandler(request)
  }
  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                  totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
    if totalBytesWritten > limit || totalBytesExpectedToWrite > limit { downloadTask.cancel() }
  }
  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}

extension DeadLineRelease {
  // Keep the old bundle until Launch Services has accepted the replacement.
  @MainActor static func replace(installed: URL, staged: URL, launch: () async throws -> Void) async throws {
    // rmdir only removes the empty item-replacement directory. If rollback
    // itself failed, the old app at the staging path must be preserved.
    defer { _ = rmdir(staged.deletingLastPathComponent().path) }
    do { try swap(installed, staged) }
    catch {
      try? FileManager.default.removeItem(at: staged)
      throw error
    }
    do {
      try await launch()
    } catch {
      try swap(installed, staged)
      try? FileManager.default.removeItem(at: staged)
      throw error
    }
    try? FileManager.default.removeItem(at: staged)
  }
}
