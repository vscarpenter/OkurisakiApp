import AppKit
import FinderSync
import OkurisakiKit
import Synchronization

/// The extension's principal class. It builds the "Send To" menu from the destination
/// store and hands each choice to the host app.
///
/// Nothing here assumes the main thread. On macOS 27.2, Finder calls `menu(for:)` and
/// the menu actions on the extension's XPC queue, and a main-actor action traps there
/// before it runs (see `docs/adr/0001-architecture.md`). `FIFinderSync`, `NSMenu`,
/// `NSMenuItem`, and `NSWorkspace` carry no main-actor annotation in this SDK, so the
/// whole class stays nonisolated.
final class FinderSync: FIFinderSync {
  private let watchedFolders: WatchedFolders
  /// The destination IDs behind the last menu Finder showed, in tag order. A click maps
  /// to the menu the user saw, even if settings changed since. The mutex guards it
  /// because Finder doesn't promise which thread builds a menu or delivers a click.
  private let menuDestinationIDs = Mutex<[UUID]>([])

  override init() {
    Log.provenance()
    watchedFolders = WatchedFolders()
    super.init()
  }

  override func menu(for menuKind: FIMenuKind) -> NSMenu? {
    guard menuKind == .contextualMenuForItems else { return nil }
    // Reading the store on every right-click means a change in settings shows up in
    // the next menu, with no Finder restart.
    let destinations = Self.loadDestinations()
    menuDestinationIDs.withLock { $0 = destinations.map(\.id) }
    return SendToMenu.make(destinations: destinations)
  }

  // MARK: Menu actions. Finder only delivers actions to methods on this class.

  @objc func sendToDestination(_ sender: NSMenuItem) {
    let selection = FIFinderSyncController.default().selectedItemURLs() ?? []
    let ids = menuDestinationIDs.withLock { $0 }
    let index = sender.tag - 1
    guard ids.indices.contains(index) else {
      Log.finder.error("No destination for tag \(sender.tag)")
      return
    }
    Log.finder.notice("Clicked tag \(sender.tag), \(selection.count) items")

    let request = SendRequest(
      id: UUID(),
      createdAt: .now,
      destinationID: ids[index],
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
    openHost(.settings)
  }

  // MARK: Store

  /// Any problem with the file shows as an empty menu. The host's settings window
  /// explains it and offers a fix.
  private static func loadDestinations() -> [Destination] {
    do {
      return try DestinationStore.load(from: AppGroup.fromMainBundle().destinationsFile())
        .destinations
    } catch {
      Log.failure("Couldn't load destinations", error)
      return []
    }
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
