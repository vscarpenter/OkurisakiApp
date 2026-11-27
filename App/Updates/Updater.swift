import AppKit
import Sparkle
import UserNotifications

/// Checks okurisaki.com for new versions with Sparkle, using the feed and public key in
/// Info.plist. Sparkle asks on the second launch whether to check automatically, so
/// nothing goes over the network before the person agrees, apart from a check they ask for.
///
/// The app usually runs in the background with no window. A new version found by a
/// scheduled check would otherwise open a window behind other apps, so it arrives as a
/// notification instead, and clicking that brings Sparkle's window forward.
final class Updater: NSObject {
  /// Posting again under this identifier replaces the notice instead of stacking a second.
  nonisolated static let noticeID = "dev.vinny.okurisaki.update"

  private lazy var controller = SPUStandardUpdaterController(
    startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)

  var updater: SPUUpdater { controller.updater }

  override init() {
    super.init()
    _ = controller
  }

  /// Brings the update window forward, or checks now if no update is waiting.
  func showUpdate() {
    NSApp.activate()
    updater.checkForUpdates()
  }

  private func postNotice(version: String) {
    let content = UNMutableNotificationContent()
    content.title = "Okurisaki \(version) is available"
    content.body = "Click to see what's new and install it."
    let request = UNNotificationRequest(identifier: Self.noticeID, content: content, trigger: nil)
    Task {
      let center = UNUserNotificationCenter.current()
      do {
        if await center.notificationSettings().authorizationStatus == .notDetermined {
          _ = try await center.requestAuthorization(options: [.alert, .sound])
        }
        guard await center.notificationSettings().authorizationStatus != .denied else {
          // With notifications off, the window is the only way to hear about the update.
          showUpdate()
          return
        }
        try await center.add(request)
      } catch {
        Log.updates.failure("Couldn't post the update notification", error)
        showUpdate()
      }
    }
  }

  private func removeNotice() {
    let center = UNUserNotificationCenter.current()
    center.removeDeliveredNotifications(withIdentifiers: [Self.noticeID])
    center.removePendingNotificationRequests(withIdentifiers: [Self.noticeID])
  }
}

// Sparkle calls its delegate on the main thread.
extension Updater: @preconcurrency SPUStandardUserDriverDelegate {
  var supportsGentleScheduledUpdateReminders: Bool { true }

  /// Sparkle shows the window itself only when it would show it right away with the app in
  /// front, such as just after the person opens settings. Its own rule also counts the
  /// first seconds after any launch, but a launch here usually comes from a Send To click,
  /// and the window would take focus from Finder. Otherwise the notification asks instead,
  /// because Sparkle would wait for the app's next activation and show nothing until then.
  func standardUserDriverShouldHandleShowingScheduledUpdate(
    _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
  ) -> Bool {
    immediateFocus && NSApp.isActive
  }

  func standardUserDriverWillHandleShowingUpdate(
    _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
  ) {
    guard !handleShowingUpdate else { return }
    postNotice(version: update.displayVersionString)
  }

  func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
    removeNotice()
  }

  func standardUserDriverWillFinishUpdateSession() {
    removeNotice()
  }
}
