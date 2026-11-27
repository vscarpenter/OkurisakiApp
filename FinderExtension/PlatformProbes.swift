import Foundation

/// Phase 1 checks of what Finder and the sandbox allow. Each one logs a result for
/// `docs/adr/0001-architecture.md`, and Phase 2 removes this file.
enum PlatformProbes {
  /// Records which thread Finder calls in on. On macOS 27.2, `menu(for:)` and the
  /// actions arrive on the XPC queue, so nothing in the extension assumes the main thread.
  static func logThread(_ entryPoint: String) {
    Log.finder.notice("\(entryPoint, privacy: .public) on main thread: \(Thread.isMainThread)")
  }

  /// Records which copy of the extension is running. A copy built by Xcode's test
  /// action carries extra entitlements that would make the read check pass.
  static func logProvenance() {
    let installed = Bundle.main.bundlePath.hasPrefix("/Applications/")
    Log.finder.notice("Running from /Applications: \(installed)")
  }

  /// Records whether the sandbox lets the extension see that a path exists. That
  /// decides whether the extension can disable missing destinations by itself.
  static func logPathChecks() {
    guard let home = realHomeFolder() else {
      Log.finder.error("Path check: getpwuid returned no home folder")
      return
    }
    var checks = [
      ("home", home),
      ("home/Desktop", home + "/Desktop"),
      ("home/Documents", home + "/Documents"),
      ("missing volume", "/Volumes/Okurisaki Probe Missing"),
    ]
    let externalVolume = FileManager.default.mountedVolumeURLs(
      includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]
    )?.first { $0.path(percentEncoded: false).hasPrefix("/Volumes/") }
    if let externalVolume {
      checks.append(("mounted volume root", externalVolume.path(percentEncoded: false)))
    }
    for (label, path) in checks {
      let exists = FileManager.default.fileExists(atPath: path)
      Log.finder.notice("Path check \(label, privacy: .public) exists: \(exists)")
    }
  }

  /// Records whether the extension can read the contents of a selected file. The
  /// answer decides whether a sandboxed edition, such as one for the Mac App Store,
  /// could copy files without the host.
  static func logFirstFileRead(in selection: [URL]) {
    for url in selection {
      let isFile: Bool
      do {
        isFile = try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile ?? false
      } catch {
        Log.failure("Read check couldn't get the item type", error)
        continue
      }
      guard isFile else { continue }
      do {
        // Mapping opens the file, which is where the sandbox allows or denies access.
        let data = try Data(contentsOf: url, options: .alwaysMapped)
        Log.finder.notice(
          "Read check: opened a selected file, first byte read: \(data.first != nil)")
      } catch {
        Log.failure("Read check couldn't open a selected file", error)
      }
      return
    }
    Log.finder.notice("Read check: no regular file in the selection")
  }

  /// The user's real home folder. Inside the sandbox, `NSHomeDirectory()` returns
  /// the extension's container instead.
  private static func realHomeFolder() -> String? {
    guard let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir else { return nil }
    return String(cString: directory)
  }
}
