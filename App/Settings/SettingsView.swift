import OkurisakiKit
import Sparkle
import SwiftUI

/// The settings window: the destinations in menu order, with controls to add, remove,
/// rename, and reorder them. Every control works from the keyboard.
struct SettingsView: View {
  @Bindable var model: DestinationsModel
  let setup: SetupStatus
  let updater: SPUUpdater

  @State private var selection = Set<UUID>()
  @State private var isChoosingFolders = false

  var body: some View {
    Group {
      if let problem = model.loadError {
        UnreadableFileNotice(
          problem: problem, failure: model.saveError, startFresh: model.startFresh)
      } else {
        VStack(spacing: 0) {
          destinationList
          if setup.notifications == .denied {
            notificationsOffNote
          }
          Divider()
          controls
          Divider()
          UpdatesBar(updater: updater)
        }
      }
    }
    .frame(minWidth: 460, minHeight: 320)
    .fileImporter(
      isPresented: $isChoosingFolders, allowedContentTypes: [.folder],
      allowsMultipleSelection: true
    ) { result in
      switch result {
      case .success(let folders):
        selection = Set(model.add(folders))
      case .failure(let error):
        Log.settings.failure("The folder picker failed", error)
      }
    }
  }

  private var destinationList: some View {
    List(selection: $selection) {
      ForEach(model.store.destinations) { destination in
        DestinationRow(
          label: $model[labelFor: destination.id],
          path: destination.path,
          isMissing: model.missingIDs.contains(destination.id))
      }
      .reorderable()
    }
    .reorderContainer(for: Destination.self) { difference in
      switch difference.destination.position {
      case .before(let target):
        model.move(difference.sources, before: target)
      case .end:
        model.move(difference.sources, before: nil)
      }
    }
    // Folders dragged in from Finder land where they're dropped.
    .dropDestination(for: URL.self) { folders, session in
      let added = model.add(folders)
      if case .before(let target) = session.reorderDestination(for: Destination.self)?.position {
        model.move(added, before: target)
      }
      selection = Set(added)
    }
    .onDeleteCommand(perform: removeSelection)
    .overlay {
      if model.store.destinations.isEmpty {
        ContentUnavailableView(
          "No Destinations", systemImage: "folder.badge.plus",
          description: Text("Add a folder, or drag one here from Finder.")
        )
        // A folder dropped on this text should reach the list underneath.
        .allowsHitTesting(false)
      }
    }
  }

  /// Copies still run with notifications off, so this says where the results went.
  private var notificationsOffNote: some View {
    Label(
      "Notifications are off, so you won't see when a copy finishes or fails. Turn them on in "
        + "System Settings › Notifications.",
      systemImage: "bell.slash"
    )
    .font(.callout)
    .foregroundStyle(.secondary)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(8)
  }

  private var controls: some View {
    HStack(spacing: 6) {
      Button("Add Folder…", systemImage: "plus") { isChoosingFolders = true }
        .keyboardShortcut("o")
        .help("Add a folder (⌘O)")
      Button("Remove", systemImage: "minus", action: removeSelection)
        .disabled(selection.isEmpty)
        .help("Remove the selected destinations (Delete)")
      Spacer()
      if let message = model.saveError {
        Text(message)
          .font(.caption)
          .foregroundStyle(.red)
      }
      Button("Move Up", systemImage: "chevron.up") { shiftSelection(by: -1) }
        .keyboardShortcut(.upArrow, modifiers: [.command, .option])
        .disabled(selection.count != 1)
        .help("Move up (⌥⌘↑)")
      Button("Move Down", systemImage: "chevron.down") { shiftSelection(by: 1) }
        .keyboardShortcut(.downArrow, modifiers: [.command, .option])
        .disabled(selection.count != 1)
        .help("Move down (⌥⌘↓)")
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.borderless)
    .padding(8)
  }

  private func removeSelection() {
    model.remove(selection)
    selection = []
  }

  private func shiftSelection(by offset: Int) {
    guard let id = selection.first, selection.count == 1 else { return }
    model.shift(id, by: offset)
  }
}

/// Shown instead of the list when the destinations file can't be read, so nothing
/// overwrites it by accident.
private struct UnreadableFileNotice: View {
  let problem: DestinationStoreError
  /// Why the last Start Fresh didn't work, if it didn't.
  let failure: String?
  let startFresh: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("Okurisaki Can't Read Its Destinations", systemImage: "exclamationmark.triangle")
    } description: {
      Text(explanation)
      if let failure {
        Text(failure)
          .foregroundStyle(.red)
      }
    } actions: {
      Button("Start Fresh", action: startFresh)
    }
  }

  private var explanation: String {
    let cause =
      switch problem {
      case .unsupportedVersion: "The destinations file comes from a newer version of Okurisaki."
      case .unreadable: "The destinations file is damaged or can't be opened."
      }
    return cause + " Start Fresh keeps the old file, renamed, and starts an empty list."
  }
}
