import AppKit
import FinderSync
import OkurisakiKit

/// A destination in the Phase 1 menu. Phase 2 replaces these with the destination store.
private struct TestDestination {
  let id: UUID
  let label: String
}

private let testDestinations = [
  TestDestination(
    id: UUID(uuidString: "0B9D3C1A-6E2F-4A7B-8C5D-1E0F2A3B4C5D")!, label: "Test Inbox"),
  TestDestination(
    id: UUID(uuidString: "7A4E2B9C-3D1F-4E6A-9B8C-5D2E1F0A3B4C")!, label: "Test Archive"),
]

/// The extension's principal class. It builds the "Send To" menu and hands each
/// choice to the host app.
///
/// Nothing here assumes the main thread. On macOS 27.2, Finder calls `menu(for:)` and
/// the menu actions on the extension's XPC queue, and a main-actor action traps there
/// before it runs (see `docs/adr/0001-architecture.md`). `FIFinderSync`, `NSMenu`,
/// `NSMenuItem`, and `NSWorkspace` carry no main-actor annotation in this SDK, so the
/// whole class stays nonisolated.
final class FinderSync: FIFinderSync {
  private let watchedFolders: WatchedFolders

  override init() {
    PlatformProbes.logThread("init")
    PlatformProbes.logProvenance()
    watchedFolders = WatchedFolders()
    super.init()
  }

  override func menu(for menuKind: FIMenuKind) -> NSMenu? {
    PlatformProbes.logThread("menu(for:)")
    guard menuKind == .contextualMenuForItems else { return nil }
    PlatformProbes.logPathChecks()
    return Self.makeSendToMenu()
  }

  // MARK: Menu actions. Finder only delivers actions to methods on this class.

  @objc func sendToDestination(_ sender: NSMenuItem) {
    PlatformProbes.logThread("sendToDestination(_:)")
    let selection = FIFinderSyncController.default().selectedItemURLs() ?? []
    Log.finder.notice(
      "Clicked tag \(sender.tag), title \(sender.title, privacy: .public), \(selection.count) items"
    )
    PlatformProbes.logFirstFileRead(in: selection)

    let index = sender.tag - 1
    guard testDestinations.indices.contains(index) else {
      Log.finder.error("No destination for tag \(sender.tag)")
      return
    }
    let request = SendRequest(
      id: UUID(),
      createdAt: .now,
      destinationID: testDestinations[index].id,
      sources: selection.map { $0.path(percentEncoded: false) }
    )
    do {
      try AppGroup.fromMainBundle().requestInbox().write(request)
    } catch {
      Log.failure("Couldn't write the request", error)
      return
    }
    openHost(.send(requestID: request.id))
  }

  @objc func editDestinations(_ sender: NSMenuItem) {
    PlatformProbes.logThread("editDestinations(_:)")
    openHost(.settings)
  }

  // MARK: Menu

  private static func makeSendToMenu() -> NSMenu {
    let submenu = NSMenu(title: "Send To")
    for (index, destination) in testDestinations.enumerated() {
      let item = NSMenuItem(
        title: destination.label, action: #selector(FinderSync.sendToDestination(_:)),
        keyEquivalent: "")
      // Finder shows copies of these items, and Phase 1 checks whether the tag survives.
      // Tags start at 1, so a lost tag (0) can't pass for the first destination.
      item.tag = index + 1
      submenu.addItem(item)
    }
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

  // MARK: Handoff

  /// Opens the URL with the containing app named explicitly, so another app that
  /// claims the `okurisaki` scheme never receives a request.
  private func openHost(_ handoff: HandoffURL) {
    let configuration = NSWorkspace.OpenConfiguration()
    // Sending files shouldn't pull focus from Finder. Settings needs its window in front.
    configuration.activates = handoff == .settings
    NSWorkspace.shared.open(
      [handoff.url], withApplicationAt: Self.hostAppURL, configuration: configuration
    ) { app, error in
      if let error {
        Log.failure("Couldn't open the host app", error)
        return
      }
      Log.finder.notice("Handed off to the host app, pid \(app?.processIdentifier ?? 0)")
    }
  }

  /// Okurisaki.app, which holds this extension at Contents/PlugIns/OkurisakiFinder.appex.
  private static var hostAppURL: URL {
    Bundle.main.bundleURL
      .deletingLastPathComponent()  // PlugIns
      .deletingLastPathComponent()  // Contents
      .deletingLastPathComponent()  // Okurisaki.app
  }
}
