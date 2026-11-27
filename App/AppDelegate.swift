import AppKit
import CopyEngine
import OkurisakiKit
import UserNotifications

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
    // Before launch finishes, so a notification click that launches the app reaches it.
    UNUserNotificationCenter.current().delegate = services?.notifier
  }

  // The menu goes in before launch finishes, because a launch URL from "Edit
  // Destinations…" opens settings before `applicationDidFinishLaunching(_:)` runs.
  func applicationWillFinishLaunching(_ notification: Notification) {
    NSApp.mainMenu = MainMenu.make()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    Log.requests.notice("Okurisaki started")
    // A launch URL has already taken its request file, so the sweep can't remove it.
    services?.handler.sweepInbox()
    // AppKit delivers a launch URL before this point, so a launch from a Finder click
    // has already been handled and needs no window. A launch from a notification click
    // needs none either, because the click shows Finder. This key marks only that
    // launch, unlike `launchIsDefaultUserInfoKey`, which saved window state also clears.
    let isNotificationLaunch =
      notification.userInfo?[NSApplication.launchUserNotificationUserInfoKey] != nil
    guard !isNotificationLaunch, !openedForURL,
      !UserDefaults.standard.bool(forKey: Self.skipLaunchWindowKey)
    else {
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
  let notifier: ResultNotifier

  static func make() -> Services? {
    do {
      let group = try AppGroup.fromMainBundle()
      let destinations = DestinationsModel(file: try group.destinationsFile())
      let windows = WindowCoordinator(destinations: destinations)
      let notifier = ResultNotifier(showSettings: windows.showSettings)
      let handler = RequestHandler(
        inbox: try group.requestInbox(), destinations: destinations, windows: windows,
        engine: CopyEngine(), notifier: notifier)
      return Services(windows: windows, handler: handler, notifier: notifier)
    } catch {
      Log.requests.failure("Can't reach the App Group container", error)
      return nil
    }
  }
}
