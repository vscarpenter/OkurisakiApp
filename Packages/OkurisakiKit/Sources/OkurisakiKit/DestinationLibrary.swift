import Foundation

/// The destinations file and the store loaded from it, as the host edits them.
///
/// After a failed load it refuses every change, so a damaged file, or one from a newer
/// version, survives until the person chooses Start Fresh. Its store always matches the
/// file, because a change counts only once it's saved.
///
/// ```swift
/// var library = DestinationLibrary(file: try group.destinationsFile())
/// try library.update { $0.add(folderAt: "/Users/me/Inbox") }
/// ```
public struct DestinationLibrary: Sendable {
  public let file: URL
  public private(set) var store = DestinationStore()
  /// Why the file couldn't be loaded. While it's set, `update` changes nothing.
  public private(set) var loadError: DestinationStoreError?

  /// Loads the file. A failure lands in `loadError` instead of throwing, so the host
  /// can explain it and offer Start Fresh.
  public init(file: URL) {
    self.file = file
    reload()
  }

  public mutating func reload() {
    do {
      store = try DestinationStore.load(from: file)
      loadError = nil
    } catch {
      store = DestinationStore()
      loadError = error
    }
  }

  /// Applies a change and saves it.
  ///
  /// - Returns: Whether the store changed. A change that alters nothing writes nothing,
  ///   and so does any change after a failed load.
  /// - Throws: The save's error. The store then stays as it was saved.
  @discardableResult
  public mutating func update(_ change: (inout DestinationStore) -> Void) throws -> Bool {
    guard loadError == nil else { return false }
    var updated = store
    change(&updated)
    guard updated != store else { return false }
    try updated.save(to: file)
    store = updated
    return true
  }

  /// Renames a file that failed to load to `destinations-unreadable-<date>.json`,
  /// keeping it, then loads again. With the file gone, that starts an empty list.
  ///
  /// - Returns: Where the old file went, or nil when the file loaded and nothing needed
  ///   setting aside.
  /// - Throws: The rename's error. The file loads again either way, so a file that
  ///   vanished in the meantime clears `loadError`.
  @discardableResult
  public mutating func startFresh(now: Date) throws -> URL? {
    guard loadError != nil else { return nil }
    defer { reload() }
    // Colons are legal in file names, but Finder shows them as slashes.
    let stamp = now.ISO8601Format().replacing(":", with: "-")
    let kept = file.deletingLastPathComponent()
      .appending(path: "destinations-unreadable-\(stamp).json")
    try FileManager.default.moveItem(at: file, to: kept)
    return kept
  }
}
