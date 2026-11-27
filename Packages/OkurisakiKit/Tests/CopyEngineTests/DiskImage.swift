import Foundation

/// A sparse disk image made and attached for one test, so copies can reach a second
/// volume without touching a real drive. Call `detach()` before removing the folder
/// that holds it, because removing a folder with a volume mounted inside it would
/// reach into the volume.
final class DiskImage {
  let mountPoint: URL
  private var isAttached = true

  /// - Parameters:
  ///   - fileSystem: A name `hdiutil create -fs` accepts, such as "APFS" or "ExFAT".
  ///   - size: A size `hdiutil` accepts, such as "64m".
  ///   - folder: Where the image and its mount point go. Tests pass their temp folder.
  init(fileSystem: String, size: String, in folder: URL) throws {
    let name = fileSystem.filter(\.isLetter)
    let image = folder.appending(path: "\(name).sparseimage").path(percentEncoded: false)
    mountPoint = folder.appending(path: "\(name) volume", directoryHint: .isDirectory)
    // FAT volume names must be short and uppercase.
    try Self.hdiutil(
      ["create", "-size", size, "-type", "SPARSE", "-fs", fileSystem, "-volname", "OKTEST", image])
    try Self.hdiutil(
      [
        "attach", "-nobrowse", "-noautoopen", "-mountpoint",
        mountPoint.path(percentEncoded: false), image,
      ])
  }

  deinit {
    detach()
  }

  func detach() {
    guard isAttached else { return }
    isAttached = false
    do {
      try Self.hdiutil(["detach", mountPoint.path(percentEncoded: false)])
    } catch {
      print("Couldn't detach the test image at \(mountPoint.path(percentEncoded: false)): \(error)")
    }
  }

  private static func hdiutil(_ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/hdiutil")
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw CocoaError(
        .executableLoad,
        userInfo: [NSLocalizedDescriptionKey: "hdiutil \(arguments[0]) failed"])
    }
  }
}
