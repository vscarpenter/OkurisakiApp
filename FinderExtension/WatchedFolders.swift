import AppKit
import FinderSync

/// Keeps Finder's watched folders in step with mounted volumes.
///
/// Watching `/` doesn't cover other volumes, so each volume root is added too, and the
/// set is rebuilt whenever a volume mounts, unmounts, or is renamed. Every update,
/// including the first, runs on the main queue, so updates never overlap, whatever
/// thread creates this object or posts the notification.
final class WatchedFolders {
  private let observers: [any NSObjectProtocol]

  init() {
    let center = NSWorkspace.shared.notificationCenter
    let names = [
      NSWorkspace.didMountNotification,
      NSWorkspace.didUnmountNotification,
      NSWorkspace.didRenameVolumeNotification,
    ]
    observers = names.map { name in
      center.addObserver(forName: name, object: nil, queue: .main) { _ in
        WatchedFolders.update()
      }
    }
    OperationQueue.main.addOperation { WatchedFolders.update() }
  }

  deinit {
    let center = NSWorkspace.shared.notificationCenter
    observers.forEach(center.removeObserver)
  }

  private static func update() {
    PlatformProbes.logThread("WatchedFolders.update()")
    let volumes =
      FileManager.default.mountedVolumeURLs(
        includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
    // mountedVolumeURLs usually includes / already. The set keeps it listed once.
    let folders = Set(volumes + [URL(filePath: "/")])
    FIFinderSyncController.default().directoryURLs = folders
    Log.finder.notice("Watching \(folders.count) folders: / and the mounted volume roots")
  }
}
