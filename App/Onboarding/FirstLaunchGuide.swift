import FinderSync
import SwiftUI
import UserNotifications

/// The live state the guide shows. The window coordinator refreshes it whenever the
/// app becomes active, such as on the way back from System Settings.
@Observable
final class SetupStatus {
  private(set) var isExtensionEnabled = false
  private(set) var notifications: UNAuthorizationStatus = .notDetermined

  func refresh() {
    isExtensionEnabled = FIFinderSyncController.isExtensionEnabled
    Task {
      notifications = await UNUserNotificationCenter.current().notificationSettings()
        .authorizationStatus
    }
  }

  func requestNotifications() {
    Task {
      do {
        _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [
          .alert, .sound,
        ])
      } catch {
        Log.settings.failure("Notification permission failed", error)
      }
      refresh()
    }
  }
}

/// The first-launch window: turn on the extension, allow notifications, and add a first
/// destination. "Done" stops it from opening again.
struct FirstLaunchGuide: View {
  let status: SetupStatus
  let destinations: DestinationsModel
  let finish: () -> Void

  @State private var isChoosingFolder = false

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 6) {
        Text("Set Up Okurisaki")
          .font(.title2.bold())
        Text("Okurisaki adds Send To to Finder's right-click menu. Three steps get it ready.")
          .foregroundStyle(.secondary)
      }
      extensionStep
      notificationStep
      destinationStep
      Text(
        "The first time you send something from Desktop, Documents, or Downloads, macOS asks "
          + "whether Okurisaki can open that folder. Choose Allow, so the copy can go ahead."
      )
      .font(.callout)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      HStack {
        Spacer()
        Button("Done", action: finish)
          .keyboardShortcut(.defaultAction)
      }
    }
    .padding(24)
    .frame(width: 480)
    .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
      switch result {
      case .success(let folder):
        destinations.add([folder])
      case .failure(let error):
        Log.settings.failure("The folder picker failed", error)
      }
    }
  }

  private var extensionStep: some View {
    GuideStep(
      number: 1, title: "Turn on the Finder extension",
      detail: status.isExtensionEnabled
        ? "Okurisaki is on, so Send To appears when you right-click in Finder."
        : "System Settings lists Okurisaki under File Providers. Switch it on there.",
      isDone: status.isExtensionEnabled
    ) {
      Button("Open System Settings") {
        FIFinderSyncController.showExtensionManagementInterface()
      }
    }
  }

  private var notificationStep: some View {
    let isOn = status.notifications == .authorized || status.notifications == .provisional
    let detail =
      switch status.notifications {
      case .denied:
        "Notifications are off. You can turn them on in System Settings › Notifications."
      case .authorized, .provisional: "Okurisaki can tell you when a copy finishes or fails."
      default: "Okurisaki tells you when a copy finishes or fails."
      }
    return GuideStep(number: 2, title: "Allow notifications", detail: detail, isDone: isOn) {
      if status.notifications == .notDetermined {
        Button("Allow Notifications", action: status.requestNotifications)
      }
    }
  }

  private var destinationStep: some View {
    let count = destinations.store.destinations.count
    return GuideStep(
      number: 3, title: "Add a destination",
      detail: count == 0
        ? "Pick a folder for the Send To menu. You can add more in Okurisaki's settings."
        : "Send To lists \(count) \(count == 1 ? "folder" : "folders"). You can add more in settings.",
      isDone: count > 0
    ) {
      Button("Add Folder…") { isChoosingFolder = true }
    }
  }
}

/// One numbered step, with a checkmark once it's done. The action shows only until then.
private struct GuideStep<Action: View>: View {
  let number: Int
  let title: String
  let detail: String
  let isDone: Bool
  @ViewBuilder let action: Action

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: isDone ? "checkmark.circle.fill" : "\(number).circle")
        .font(.title2)
        .foregroundStyle(isDone ? Color.green : Color.secondary)
        .accessibilityLabel(isDone ? "Step \(number), done" : "Step \(number)")
      VStack(alignment: .leading, spacing: 6) {
        Text(title)
          .font(.headline)
        Text(detail)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        if !isDone {
          action
        }
      }
    }
  }
}
