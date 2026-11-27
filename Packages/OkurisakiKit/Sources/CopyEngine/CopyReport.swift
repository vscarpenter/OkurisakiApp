import Foundation

/// What happened to one batch: every item copied and where it went, every item that
/// failed and why, or the destination problem that stopped the batch before it began.
public struct CopyReport: Equatable, Sendable {
  public let destination: URL
  /// Why the batch couldn't start. When it's set, nothing was tried.
  public let problem: DestinationProblem?
  /// How many items the batch asked for.
  public let itemCount: Int
  public let copied: [CopiedItem]
  public let failed: [FailedItem]
}

public struct CopiedItem: Equatable, Sendable {
  /// The path the request named.
  public let source: String
  /// Where the copy landed, under its final name.
  public let copy: URL
}

public struct FailedItem: Equatable, Sendable {
  /// The path the request named.
  public let source: String
  public let reason: CopyFailure
}

/// Why one item wasn't copied.
public enum CopyFailure: Error, Equatable, Sendable {
  /// The item is gone, or the request named it with a relative path.
  case missing
  /// The destination disappeared partway through the batch, as when a drive is
  /// unplugged. The items after it aren't tried.
  case destinationGone
  /// The item is a folder that holds the destination, or is the destination.
  case intoItself
  /// The item is a cloud placeholder whose contents aren't on this Mac.
  case notDownloaded
  /// File permissions don't allow reading the item or something inside it.
  case noPermission
  /// macOS refused access. In a folder macOS protects, its privacy settings decide.
  case notPermitted(protectedFolder: Bool)
  case outOfSpace
  case nameTooLong
  /// Any other error, by its POSIX code.
  case other(Int32)

  init(errno code: Int32, path: String, home: String) {
    switch code {
    case ENOENT, ENOTDIR: self = .missing
    case EACCES: self = .noPermission
    case EPERM:
      self = .notPermitted(protectedFolder: CopyEngine.isProtectedFolder(path, home: home))
    case ENOSPC, EDQUOT: self = .outOfSpace
    case ENAMETOOLONG: self = .nameTooLong
    default: self = .other(code)
    }
  }
}

/// Why a batch couldn't start.
public enum DestinationProblem: Equatable, Sendable {
  /// The folder is gone, isn't a folder anymore, or sits on a drive that isn't mounted.
  case missing
  /// File permissions don't allow adding items to the folder.
  case noPermission
  /// macOS refused access, for example because the folder is locked.
  case notPermitted(protectedFolder: Bool)
  /// The folder is on a read-only volume.
  case readOnly
  /// Any other error, by its POSIX code.
  case other(Int32)

  init(errno code: Int32, path: String, home: String) {
    switch code {
    case ENOENT, ENOTDIR: self = .missing
    case EACCES: self = .noPermission
    case EPERM:
      self = .notPermitted(protectedFolder: CopyEngine.isProtectedFolder(path, home: home))
    case EROFS: self = .readOnly
    default: self = .other(code)
    }
  }
}
