import AppKit
import OkurisakiKit

/// Builds the "Send To" menu from the destination store.
enum SendToMenu {
  /// Destinations in store order, then a separator and "Edit Destinations…". Tag `n` is
  /// the destination at index `n - 1`. Tags start at 1, so a lost tag (0) can't pass for
  /// the first destination.
  static func make(destinations: [Destination]) -> NSMenu {
    let submenu = NSMenu(title: "Send To")
    // Without this, AppKit re-enables every item that has an action, including the
    // destinations that are missing.
    submenu.autoenablesItems = false

    if destinations.isEmpty {
      let empty = NSMenuItem(title: "No Destinations", action: nil, keyEquivalent: "")
      empty.isEnabled = false
      submenu.addItem(empty)
    }
    var disabled = 0
    for (index, destination) in destinations.enumerated() {
      let item = NSMenuItem(
        title: destination.label, action: #selector(FinderSync.sendToDestination(_:)),
        keyEquivalent: "")
      item.tag = index + 1
      item.isEnabled = isAvailable(destination)
      disabled += item.isEnabled ? 0 : 1
      submenu.addItem(item)
    }
    Log.finder.notice("Built the menu: \(destinations.count) destinations, \(disabled) disabled")

    submenu.addItem(.separator())
    submenu.addItem(
      NSMenuItem(
        title: "Edit Destinations…", action: #selector(FinderSync.editDestinations(_:)),
        keyEquivalent: ""))

    let sendTo = NSMenuItem(title: "Send To", action: nil, keyEquivalent: "")
    sendTo.submenu = submenu
    let menu = NSMenu(title: "")
    menu.addItem(sendTo)
    return menu
  }

  /// A destination is available when its folder exists. The sandbox allows that check
  /// on any path (ADR 0001).
  private static func isAvailable(_ destination: Destination) -> Bool {
    isFolder(destination.path) || bookmarkFindsFolder(destination)
  }

  /// Phase 2 asks whether the sandboxed extension can follow the bookmark of a folder
  /// that moved while the host wasn't running. The log records each attempt for the ADR.
  private static func bookmarkFindsFolder(_ destination: Destination) -> Bool {
    guard let bookmark = destination.bookmark else { return false }
    do {
      var isStale = false
      let url = try URL(
        resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
        relativeTo: nil, bookmarkDataIsStale: &isStale)
      let path = url.path(percentEncoded: false)
      let found = isFolder(path) && !Destination.isInTrash(path)
      Log.finder.notice("Bookmark probe: resolved, folder exists: \(found), stale: \(isStale)")
      return found
    } catch {
      Log.failure("Bookmark probe: couldn't resolve", error)
      return false
    }
  }

  private static func isFolder(_ path: String) -> Bool {
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
      && isDirectory.boolValue
  }
}
