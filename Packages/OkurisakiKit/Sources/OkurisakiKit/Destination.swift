import Foundation

/// A folder in the "Send To" menu.
///
/// ```swift
/// let destination = Destination(label: "Inbox", path: "/Users/me/Inbox")
/// ```
public struct Destination: Codable, Equatable, Identifiable, Sendable {
  public let id: UUID
  /// The name the menu shows.
  public var label: String
  /// The folder's absolute path when the host last checked it, with no trailing slash.
  public var path: String
  /// Ordinary bookmark data. It finds the folder again after a move or rename.
  public var bookmark: Data?

  public init(id: UUID = UUID(), label: String, path: String, bookmark: Data? = nil) {
    self.id = id
    self.label = label
    self.path = path
    self.bookmark = bookmark
  }

  /// Whether a path lies inside a Trash folder. A bookmark follows a folder into the
  /// Trash, so a destination found there counts as missing, not moved.
  ///
  /// ```swift
  /// Destination.isInTrash("/Users/me/.Trash/Inbox")  // true
  /// ```
  public static func isInTrash(_ path: String) -> Bool {
    path.split(separator: "/").contains { $0 == ".Trash" || $0 == ".Trashes" }
  }
}
