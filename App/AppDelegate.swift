import AppKit
import OkurisakiKit

/// Receives `okurisaki://` URLs from the Finder extension, whether they launched the
/// app or reached it while it was running. It also decides which window, if any, a
/// launch opens.
final class AppDelegate: NSObject, NSApplicationDelegate {
  /// `scripts/install-dev.sh` passes this as a launch argument, so its launch-and-quit
  /// step opens no window.
  static let skipLaunchWindowKey = "OkurisakiSkipLaunchWindow"

  private let services: Services?
  private var openedForURL = false

  override init() {
    services = Services.make()
    super.init()
  }

  // The menu goes in before launch finishes, because a launch URL from "Edit
  // Destinations…" opens settings before `applicationDidFinishLaunching(_:)` runs.
  func applicationWillFinishLaunching(_ notification: Notification) {
    NSApp.mainMenu = MainMenu.make()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    Log.requests.notice("Okurisaki started")
    // AppKit delivers a launch URL before this point, so a launch from a Finder click
    // has already been handled and needs no window.
    guard !openedForURL, !UserDefaults.standard.bool(forKey: Self.skipLaunchWindowKey) else {
      return
    }
    services?.windows.showLaunchWindow()
  }

  /// Opening the app again from Finder while it runs shows a window instead of nothing.
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if !hasVisibleWindows {
      services?.windows.showLaunchWindow()
    }
    return true
  }

  /// The app stays running in the background after its windows close, so the next
  /// Finder click doesn't have to launch it.
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    false
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    openedForURL = true
    guard let services else {
      Log.requests.error(
        "Ignored \(urls.count) URLs because the App Group container is unavailable")
      return
    }
    urls.forEach(services.handler.handle)
  }

  @objc func showSettings(_ sender: Any?) {
    services?.windows.showSettings()
  }
}

/// Everything that depends on the App Group container. Without the container, the app
/// can't do anything useful, so it logs a fault and stays quiet.
private struct Services {
  let windows: WindowCoordinator
  let handler: RequestHandler

  static func make() -> Services? {
    do {
      let group = try AppGroup.fromMainBundle()
      let destinations = DestinationsModel(file: try group.destinationsFile())
      let windows = WindowCoordinator(destinations: destinations)
      let handler = RequestHandler(
        inbox: try group.requestInbox(), destinations: destinations, windows: windows)
      return Services(windows: windows, handler: handler)
    } catch {
      Log.requests.failure("Can't reach the App Group container", error)
      return nil
    }
  }
}
