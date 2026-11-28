import Foundation
import Observation
import OkurisakiKit

/// The host's live copy of the destinations. Every edit saves the file at once, so the
/// extension's next menu shows it.
@Observable
final class DestinationsModel {
  private var library: DestinationLibrary
  /// Destinations whose folders can't be found right now.
  private(set) var missingIDs: Set<UUID> = []
  /// The last failure to save or to set the file aside, shown until a change saves.
  private(set) var saveError: String?

  var store: DestinationStore { library.store }
  /// Why the file couldn't be read. While it's set, editing is off, so the host never
  /// overwrites a file it couldn't read.
  var loadError: DestinationStoreError? { library.loadError }

  init(file: URL) {
    library = DestinationLibrary(file: file)
    if let loadError {
      Log.settings.failure("Couldn't load destinations", loadError)
    }
    refreshLocations()
  }

  /// A projection for row bindings. Setting it renames, and a blank label is ignored.
  subscript(labelFor id: UUID) -> String {
    get { store.destination(withID: id)?.label ?? "" }
    set { edit { $0.rename(id, to: newValue) } }
  }

  // MARK: Editing

  /// Adds each folder, skipping files, packages such as apps, and folders already listed.
  ///
  /// - Returns: The IDs of the added or already listed folders, so the caller can
  ///   select them.
  @discardableResult
  func add(_ urls: [URL]) -> [UUID] {
    let folders = urls.compactMap(Self.canonicalFolder)
    var ids: [UUID] = []
    edit { store in
      for folder in folders {
        let path = folder.path(percentEncoded: false)
        ids.append(
          store.add(
            folderAt: path,
            label: FileManager.default.displayName(atPath: path),
            bookmark: Self.bookmark(for: folder)))
      }
    }
    refreshLocations()
    // After a failed save, the new IDs name rows that don't exist.
    return ids.filter { store.destination(withID: $0) != nil }
  }

  func remove(_ ids: Set<UUID>) {
    edit { $0.remove(ids) }
  }

  func move(_ ids: [UUID], before target: UUID?) {
    edit { $0.move(ids, before: target) }
  }

  func shift(_ id: UUID, by offset: Int) {
    edit { $0.shift(id, by: offset) }
  }

  /// Sets an unreadable file aside under a new name, keeping it, and starts an empty list.
  func startFresh() {
    do {
      try library.startFresh(now: .now)
      Log.settings.notice("Set the unreadable destinations file aside")
      saveError = nil
    } catch {
      Log.settings.failure("Couldn't set the destinations file aside", error)
      // A file that vanished in the meantime loads as an empty list, which is fine.
      saveError =
        loadError == nil ? nil : "Okurisaki couldn't rename the old file, so it's still in place."
    }
    refreshLocations()
  }

  /// Applies an edit through the library, which saves it and refuses it after a failed
  /// load.
  ///
  /// - Returns: Whether anything changed.
  @discardableResult
  private func edit(_ change: (inout DestinationStore) -> Void) -> Bool {
    do {
      let changed = try library.update(change)
      if changed {
        saveError = nil
      }
      return changed
    } catch {
      Log.settings.failure("Couldn't save destinations", error)
      saveError = "Okurisaki couldn't save that change, so Finder still shows the saved list."
      return false
    }
  }
}

// MARK: Finding folders

extension DestinationsModel {
  /// Finds each destination's folder through its bookmark, records any that moved, and
  /// flags the ones it can't find. Runs at launch, when settings open, when the app
  /// becomes active, and once a request passes validation.
  func refreshLocations() {
    guard loadError == nil else {
      missingIDs = []
      return
    }
    var missing = Set<UUID>()
    var moved: [(id: UUID, path: String, bookmark: Data?)] = []
    for destination in store.destinations {
      guard let found = Self.locate(destination) else {
        missing.insert(destination.id)
        continue
      }
      if found.path != destination.path || found.bookmark != nil {
        moved.append((destination.id, found.path, found.bookmark))
      }
    }
    missingIDs = missing
    let changed = edit { store in
      for item in moved {
        store.relocate(item.id, to: item.path, bookmark: item.bookmark)
      }
    }
    if changed {
      Log.settings.notice("Updated the location of moved destinations")
    }
  }

  /// The folder's current path, plus a fresh bookmark when the old one went stale.
  /// The bookmark wins over the stored path, because it follows the folder the user
  /// picked. A folder in the Trash counts as missing.
  private static func locate(_ destination: Destination) -> (path: String, bookmark: Data?)? {
    if let bookmark = destination.bookmark {
      do {
        var isStale = false
        let url = try URL(
          resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
          relativeTo: nil, bookmarkDataIsStale: &isStale)
        let path = url.path(percentEncoded: false)
        if isFolder(url), !Destination.isInTrash(path) {
          return (path, isStale ? Self.bookmark(for: url) : nil)
        }
      } catch {
        Log.settings.failure("A destination's bookmark didn't resolve", error)
      }
    }
    return isFolder(URL(filePath: destination.path)) ? (destination.path, nil) : nil
  }

  /// The folder a picked or dropped item names, spelled the way its bookmark resolves
  /// later: symbolic links followed and `/private` kept. Without that, the first
  /// refresh would respell the path, and adding the same folder again would duplicate
  /// it. Files and packages, such as apps, return nil.
  private static func canonicalFolder(_ url: URL) -> URL? {
    let resolved = url.resolvingSymlinksInPath()
    guard
      let path = try? resolved.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath,
      let kind = try? URL(filePath: path).resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
      kind.isDirectory == true, kind.isPackage != true
    else { return nil }
    return URL(filePath: path)
  }

  private static func isFolder(_ url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
  }

  private static func bookmark(for folder: URL) -> Data? {
    do {
      return try folder.bookmarkData()
    } catch {
      Log.settings.failure("Couldn't make a bookmark", error)
      return nil
    }
  }
}
