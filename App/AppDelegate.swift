import AppKit
import OkurisakiKit

/// Receives `okurisaki://` URLs from the Finder extension, whether they launched the
/// app or reached it while it was already running.
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let handler: RequestHandler?

  override init() {
    do {
      handler = RequestHandler(inbox: try AppGroup.fromMainBundle().requestInbox())
    } catch {
      Log.requests.fault(
        "Can't reach the App Group container: \(String(describing: error), privacy: .public)")
      handler = nil
    }
    super.init()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    Log.requests.notice("Okurisaki started")
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard let handler else {
      Log.requests.error(
        "Ignored \(urls.count) URLs because the App Group container is unavailable")
      return
    }
    urls.forEach(handler.handle)
  }
}
