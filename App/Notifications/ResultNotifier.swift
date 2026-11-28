import AppKit
import CopyEngine
import UserNotifications

/// Posts one notification per batch, and shows the destination in Finder when someone
/// clicks it.
///
/// It becomes the notification center's delegate before launch finishes, so a click
/// that relaunches the app still reaches it. The center has one delegate, so clicks on
/// the updater's notice come here too. It doesn't need the App Group container, so that
/// notice still works when the container is unavailable.
final class ResultNotifier: NSObject, UNUserNotificationCenterDelegate {
  nonisolated private static let destinationKey = "destination"

  /// Shows settings when a clicked notification names a folder that's gone, because
  /// settings flags it. It's set once the windows exist, which needs the container.
  var showSettings: () -> Void = {}
  private let showUpdate: () -> Void

  init(showUpdate: @escaping () -> Void) {
    self.showUpdate = showUpdate
  }

  func post(_ report: CopyReport, label: String) {
    let summary = CopySummary(report, destinationLabel: label)
    let content = UNMutableNotificationContent()
    content.title = summary.title
    content.body = summary.body
    content.userInfo = [Self.destinationKey: report.destination.path(percentEncoded: false)]
    let request = UNNotificationRequest(
      identifier: UUID().uuidString, content: content, trigger: nil)
    Task {
      let center = UNUserNotificationCenter.current()
      do {
        // Someone who skipped the guide gets asked on their first copy instead.
        if await center.notificationSettings().authorizationStatus == .notDetermined {
          _ = try await center.requestAuthorization(options: [.alert, .sound])
        }
        try await center.add(request)
      } catch {
        Log.requests.failure("Couldn't post the copy notification", error)
      }
    }
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    if response.notification.request.identifier == Updater.noticeID {
      await openUpdate()
      return
    }
    let path = response.notification.request.content.userInfo[Self.destinationKey] as? String
    await reveal(path)
  }

  /// Shows the banner even while settings is open and the app is in front.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .list]
  }

  private func openUpdate() {
    showUpdate()
  }

  private func reveal(_ path: String?) {
    var isFolder: ObjCBool = false
    if let path, FileManager.default.fileExists(atPath: path, isDirectory: &isFolder),
      isFolder.boolValue,
      NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
    {
      return
    }
    showSettings()
  }
}
