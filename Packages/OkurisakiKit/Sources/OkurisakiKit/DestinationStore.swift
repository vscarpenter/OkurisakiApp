import Foundation

/// The ordered list of destinations, and the `destinations.json` file that holds it.
///
/// The host edits the list and saves it in the App Group container. The extension
/// loads it on every right-click, so a change shows up in Finder's next menu.
///
/// ```swift
/// var store = try DestinationStore.load(from: file)
/// let id = store.add(folderAt: "/Users/me/Inbox")
/// store.rename(id, to: "To Read")
/// try store.save(to: file)
/// ```
public struct DestinationStore: Equatable, Sendable {
  /// The file format this code writes and the only one it reads.
  public static let currentVersion = 1
  /// The file's name in the App Group container.
  public static let fileName = "destinations.json"

  /// The destinations in menu order.
  public private(set) var destinations: [Destination]

  public init(destinations: [Destination] = []) {
    self.destinations = destinations
  }

  public func destination(withID id: UUID) -> Destination? {
    destinations.first { $0.id == id }
  }

  // MARK: Editing

  /// Adds a folder at the end of the list, unless it's already listed.
  ///
  /// - Parameter label: The menu name. Blank or nil uses the folder's name. When that's
  ///   blank too, it uses the whole path, because the file can't hold a blank label.
  /// - Returns: The new destination's ID, or the listed destination's ID.
  @discardableResult
  public mutating func add(folderAt path: String, label: String? = nil, bookmark: Data? = nil)
    -> UUID
  {
    let path = Self.normalized(path)
    if let listed = destinations.first(where: { $0.path == path }) {
      return listed.id
    }
    let candidates = [label ?? "", URL(filePath: path).lastPathComponent].map(Self.trimmed)
    let destination = Destination(
      label: candidates.first { !$0.isEmpty } ?? path,
      path: path,
      bookmark: bookmark)
    destinations.append(destination)
    return destination.id
  }

  /// Renames a destination. A blank label keeps the old one, because the menu can't
  /// show an empty item.
  public mutating func rename(_ id: UUID, to label: String) {
    let label = Self.trimmed(label)
    guard !label.isEmpty, let index = index(of: id) else { return }
    destinations[index].label = label
  }

  /// Moves destinations, keeping their relative order, so they sit just before
  /// `target`, or at the end when `target` is nil. That's the shape of the
  /// `ReorderDifference` SwiftUI reports when a drag to reorder ends.
  public mutating func move(_ ids: [UUID], before target: UUID?) {
    let moving = Set(ids)
    // The target can be moving too, so find the spot before removing anything: the
    // first destination at or after the target that stays put.
    let anchor = target.flatMap(index(of:)).flatMap { start in
      destinations[start...].first { !moving.contains($0.id) }?.id
    }
    var moved: [Destination] = []
    destinations.removeAll { destination in
      guard moving.contains(destination.id) else { return false }
      moved.append(destination)
      return true
    }
    let position = anchor.flatMap(index(of:)) ?? destinations.endIndex
    destinations.insert(contentsOf: moved, at: position)
  }

  /// Moves one destination up (a negative offset) or down (a positive one), stopping at
  /// either end. Keyboard reordering uses it.
  public mutating func shift(_ id: UUID, by offset: Int) {
    guard let from = index(of: id) else { return }
    let to = min(max(from + offset, 0), destinations.count - 1)
    guard to != from else { return }
    destinations.insert(destinations.remove(at: from), at: to)
  }

  public mutating func remove(_ ids: Set<UUID>) {
    destinations.removeAll { ids.contains($0.id) }
  }

  /// Records where a destination's folder is now, after the host resolves its bookmark.
  ///
  /// - Parameter bookmark: A fresh bookmark, or nil to keep the current one.
  public mutating func relocate(_ id: UUID, to path: String, bookmark: Data? = nil) {
    guard let index = index(of: id) else { return }
    destinations[index].path = Self.normalized(path)
    if let bookmark {
      destinations[index].bookmark = bookmark
    }
  }

  // MARK: The file

  /// Loads the list. A missing file means an empty list, because nothing has been
  /// added yet.
  public static func load(from file: URL) throws(DestinationStoreError) -> DestinationStore {
    let data: Data
    do {
      data = try Data(contentsOf: file)
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
      return DestinationStore()
    } catch {
      throw .unreadable
    }

    do {
      return DestinationStore(
        destinations: try JSONDecoder().decode(StoreFile.self, from: data).destinations)
    } catch let error as DestinationStoreError {
      throw error
    } catch {
      throw .unreadable
    }
  }

  /// Saves the list atomically, so the extension never reads half a file.
  public func save(to file: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(StoreFile(destinations: destinations))
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: file, options: .atomic)
  }

  // MARK: Helpers

  private func index(of id: UUID) -> Int? {
    destinations.firstIndex { $0.id == id }
  }

  /// Drops trailing slashes, which Finder adds to folder paths, so one folder always
  /// has one spelling.
  private static func normalized(_ path: String) -> String {
    var path = path
    while path.count > 1, path.hasSuffix("/") {
      path.removeLast()
    }
    return path
  }

  private static func trimmed(_ label: String) -> String {
    label.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

/// Why the destinations file couldn't be used.
public enum DestinationStoreError: Error, Equatable {
  /// The file came from a newer version of Okurisaki.
  case unsupportedVersion(Int)
  /// The file exists but couldn't be read or decoded.
  case unreadable
}

/// The file's layout on disk. It checks the version before anything else, so a file in
/// a future format fails clearly instead of being misread. Then it checks the rules
/// Okurisaki's own edits keep, because a file that breaks one came from somewhere else.
private struct StoreFile: Codable {
  var version: Int
  var destinations: [Destination]

  init(destinations: [Destination]) {
    self.version = DestinationStore.currentVersion
    self.destinations = destinations
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let version = try container.decode(Int.self, forKey: .version)
    guard version <= DestinationStore.currentVersion else {
      throw DestinationStoreError.unsupportedVersion(version)
    }
    guard version == DestinationStore.currentVersion else { throw DestinationStoreError.unreadable }
    self.version = version
    self.destinations = try container.decode([Destination].self, forKey: .destinations)
    guard Self.followsTheRules(destinations) else { throw DestinationStoreError.unreadable }
  }

  /// IDs are unique, so the settings list and the menu's tags can tell rows apart.
  /// Paths are absolute, and labels aren't blank.
  private static func followsTheRules(_ destinations: [Destination]) -> Bool {
    Set(destinations.map(\.id)).count == destinations.count
      && destinations.allSatisfy { destination in
        destination.path.hasPrefix("/")
          && !destination.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      }
  }
}
