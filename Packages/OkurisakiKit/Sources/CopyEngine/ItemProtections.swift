import Foundation

/// The lock and access control list a copy takes from its source, lifted so the copy
/// can be renamed, then put back.
///
/// `COPYFILE_ALL` copies a source's lock (`UF_IMMUTABLE`), its append-only flag, and
/// its ACL. A lock stops the hidden copy from being renamed to its final name, and so
/// does an ACL that denies deleting, like the one on Desktop, Documents, and Downloads.
final class LiftedProtections {
  static let blockingFlags = UInt32(UF_IMMUTABLE | UF_APPEND)
  private let flags: UInt32
  private let acl: acl_t?

  /// Lifts the protections from the item at `path` and keeps them for `restore`. If
  /// lifting fails, the rename fails, and the engine reports that.
  init(liftingFrom path: String) {
    var info = stat()
    flags = lstat(path, &info) == 0 ? info.st_flags : 0
    acl = acl_get_link_np(path, ACL_TYPE_EXTENDED)
    // The lock comes off first, because a locked item refuses a new ACL.
    if flags & Self.blockingFlags != 0 {
      _ = lchflags(path, flags & ~Self.blockingFlags)
    }
    if acl != nil {
      Self.removeACL(at: path)
    }
  }

  deinit {
    if let acl {
      acl_free(UnsafeMutableRawPointer(acl))
    }
  }

  /// Puts the protections back on the item, now at `path`. The ACL goes back before
  /// the lock, for the same reason.
  ///
  /// - Returns: nil when everything went back, or the first error.
  func restore(at path: String) -> Int32? {
    var failure: Int32?
    if let acl, acl_set_link_np(path, ACL_TYPE_EXTENDED, acl) != 0 {
      failure = errno
    }
    if flags & Self.blockingFlags != 0, lchflags(path, flags) != 0 {
      failure = failure ?? errno
    }
    return failure
  }

  @discardableResult
  static func removeACL(at path: String) -> Bool {
    guard let empty = acl_init(0) else { return false }
    defer { acl_free(UnsafeMutableRawPointer(empty)) }
    return acl_set_link_np(path, ACL_TYPE_EXTENDED, empty) == 0
  }
}

extension CopyEngine {
  /// Clears what stops a partial copy from being removed: locks, ACLs, and folders
  /// without write permission. It starts at the copy's own hidden item and never
  /// follows a symbolic link. Anything it can't clear makes the removal fail, and the
  /// engine logs that.
  static func makeRemovable(_ path: String) {
    var info = stat()
    guard lstat(path, &info) == 0 else { return }
    if info.st_flags & LiftedProtections.blockingFlags != 0 {
      _ = lchflags(path, info.st_flags & ~LiftedProtections.blockingFlags)
    }
    LiftedProtections.removeACL(at: path)
    guard info.st_mode & S_IFMT == S_IFDIR else { return }
    _ = lchmod(path, (info.st_mode & 0o7777) | S_IRWXU)
    guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else { return }
    for name in names {
      makeRemovable(path + "/" + name)
    }
  }
}
