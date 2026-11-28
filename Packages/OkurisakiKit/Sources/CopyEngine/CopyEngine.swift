import Foundation
import os

/// Copies a batch of items into one folder, one item at a time, and never overwrites.
///
/// Each item is copied to a hidden name that only this copy uses, then renamed to its
/// final name with an exclusive rename. A name that's taken moves on to the next
/// Finder-style name, and nothing is ever replaced. A failed item's partial copy is
/// removed, and since the hidden name was this copy's alone, nothing else can be.
///
/// ```swift
/// let report = await CopyEngine().copy(["/Users/me/Desktop/report.pdf"], into: inbox)
/// ```
public struct CopyEngine: Sendable {
  /// Clones on APFS when source and destination share a volume, copies otherwise,
  /// recurses into folders and packages, and never follows a symbolic link.
  private static let copyFlags =
    copyfile_flags_t(COPYFILE_ALL) | copyfile_flags_t(COPYFILE_RECURSIVE)
    | copyfile_flags_t(COPYFILE_CLONE) | copyfile_flags_t(COPYFILE_NOFOLLOW)
    | copyfile_flags_t(COPYFILE_EXCL)
  /// The same, without cloning, for the folders `copyToTemporary` explains.
  private static let copyFlagsWithoutCloning = copyFlags & ~copyfile_flags_t(COPYFILE_CLONE)
  /// How many names a collision tries before the item fails.
  static let maxAttempts = 10_000
  private static let log = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki", category: "copy")

  private let home: String
  private let isDownloaded: @Sendable (URL) -> Bool

  /// - Parameters:
  ///   - home: The home folder, for naming the privacy setting that blocked an item.
  ///   - isDownloaded: Whether an item's contents are on this Mac. Tests inject it,
  ///     because a real cloud placeholder can't be made in a temporary folder.
  public init(
    home: String = NSHomeDirectory(),
    isDownloaded: @escaping @Sendable (URL) -> Bool = CopyEngine.isDownloadedLocally
  ) {
    self.home = home
    self.isDownloaded = isDownloaded
  }

  /// Copies each source into `destination`, in order, off the main actor.
  ///
  /// - Parameter sources: Absolute paths, as the request names them.
  @concurrent
  public func copy(_ sources: [String], into destination: URL) async -> CopyReport {
    let folder = Self.withoutTrailingSlash(destination.path(percentEncoded: false))
    if let problem = checkDestination(folder) {
      return CopyReport(
        destination: destination, problem: problem, itemCount: sources.count, copied: [],
        failed: [])
    }
    let enclosing = Self.folderChain(of: folder)
    var copied: [CopiedItem] = []
    var failed: [FailedItem] = []
    items: for (index, source) in sources.enumerated() {
      switch copyItem(source, into: folder, enclosing: enclosing) {
      case .success(let copy):
        copied.append(CopiedItem(source: source, copy: copy))
      case .failure(.missing) where !Self.isFolder(folder):
        // The destination went away, as when a drive is unplugged, so the item wasn't
        // missing after all, and nothing after it can copy either.
        failed += sources[index...].map { FailedItem(source: $0, reason: .destinationGone) }
        break items
      case .failure(let reason):
        failed.append(FailedItem(source: source, reason: reason))
      }
    }
    return CopyReport(
      destination: destination, problem: nil, itemCount: sources.count, copied: copied,
      failed: failed)
  }

  // MARK: The destination

  /// Writing a probe file is the one check that sees permissions, locks, read-only
  /// volumes, and macOS privacy all at once.
  private func checkDestination(_ folder: String) -> DestinationProblem? {
    var info = stat()
    guard stat(folder, &info) == 0 else {
      return DestinationProblem(errno: errno, path: folder, home: home)
    }
    guard info.st_mode & S_IFMT == S_IFDIR else { return .missing }
    let probe = folder + "/.okurisaki-check-" + UUID().uuidString
    let descriptor = open(probe, O_CREAT | O_EXCL | O_WRONLY, 0o600)
    guard descriptor >= 0 else {
      return DestinationProblem(errno: errno, path: folder, home: home)
    }
    close(descriptor)
    if unlink(probe) != 0 {
      let code = errno
      Self.log.error("Couldn't remove the write check file: errno \(code, privacy: .public)")
    }
    return nil
  }

  private static func isFolder(_ path: String) -> Bool {
    var info = stat()
    return stat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
  }

  /// The identity of the destination and of every folder above it, links resolved.
  /// A selected folder in this set would be copied into itself.
  static func folderChain(of folder: String) -> Set<FileID> {
    guard let resolved = realpath(folder, nil) else { return [] }
    var path = String(cString: resolved)
    free(resolved)
    var chain = Set<FileID>()
    while true {
      var info = stat()
      if lstat(path, &info) == 0 {
        chain.insert(FileID(info))
      }
      guard path != "/" else { return chain }
      path = (path as NSString).deletingLastPathComponent
    }
  }

  // MARK: One item

  private func copyItem(_ named: String, into folder: String, enclosing: Set<FileID>)
    -> Result<URL, CopyFailure>
  {
    // The extension writes folders with a trailing slash, which would make lstat
    // follow a link at the end of the path.
    let source = Self.withoutTrailingSlash(named)
    guard source.hasPrefix("/") else { return .failure(.missing) }
    var info = stat()
    guard lstat(source, &info) == 0 else { return .failure(failure(errno, at: source)) }
    let isDirectory = info.st_mode & S_IFMT == S_IFDIR
    if isDirectory, enclosing.contains(FileID(info)) {
      return .failure(.intoItself)
    }
    let url = URL(filePath: source)
    guard isDownloaded(url) else { return .failure(.notDownloaded) }

    let temporary = folder + "/.okurisaki-copy-" + UUID().uuidString
    if let failure = copyToTemporary(source, temporary, isDirectory: isDirectory) {
      return .failure(failure)
    }
    let protections = LiftedProtections(liftingFrom: temporary)
    let namer = CopyNamer(original: url.lastPathComponent, isFolder: isDirectory && !isPackage(url))
    let claimed = claimName(for: temporary, in: folder, namer: namer, isDirectory: isDirectory)
    switch claimed {
    case .success(let copy):
      // The copy is whole either way, so a lock that didn't go back is only logged.
      let path = Self.withoutTrailingSlash(copy.path(percentEncoded: false))
      if let code = protections.restore(at: path) {
        Self.log.error("Couldn't put a copy's lock or ACL back: errno \(code, privacy: .public)")
      }
    case .failure:
      removePartialCopy(temporary)
    }
    return claimed
  }

  /// Copies the item to its hidden name, or says why it couldn't.
  ///
  /// Cloning gives each new folder its final permissions and lock before filling it,
  /// so a read-only or locked folder, or an item holding one, fails with `EACCES` or
  /// `EPERM`. A plain copy sets those afterward, so a folder that fails that way gets a
  /// second try without cloning. Its files are full copies then, not clones.
  private func copyToTemporary(_ source: String, _ temporary: String, isDirectory: Bool)
    -> CopyFailure?
  {
    var code = attemptCopy(source, to: temporary, flags: Self.copyFlags)
    if isDirectory, code == EACCES || code == EPERM {
      code = attemptCopy(source, to: temporary, flags: Self.copyFlagsWithoutCloning)
    }
    return code == 0 ? nil : failure(code, at: source)
  }

  /// Returns 0, or the error after removing whatever the failed copy left.
  private func attemptCopy(_ source: String, to temporary: String, flags: copyfile_flags_t)
    -> Int32
  {
    guard copyfile(source, temporary, nil, flags) != 0 else { return 0 }
    let code = errno
    removePartialCopy(temporary)
    return code
  }

  /// Renames the finished copy to the first free name. The rename fails instead of
  /// replacing anything, so there's no gap between finding a name and taking it.
  private func claimName(
    for temporary: String, in folder: String, namer: CopyNamer, isDirectory: Bool
  ) -> Result<URL, CopyFailure> {
    for attempt in 0..<Self.maxAttempts {
      let target = folder + "/" + namer.name(attempt: attempt)
      if Self.renameExclusively(temporary, to: target) == 0 {
        let hint: URL.DirectoryHint = isDirectory ? .isDirectory : .notDirectory
        return .success(URL(filePath: target, directoryHint: hint))
      }
      let code = errno
      guard code == EEXIST else { return .failure(Self.renameFailure(code)) }
    }
    return .failure(.other(EEXIST))
  }

  /// Why a rename failed, when the name wasn't taken. The source was read already, so
  /// the cause is on the destination's side.
  private static func renameFailure(_ code: Int32) -> CopyFailure {
    switch code {
    case ENOENT, ENOTDIR: .missing
    case ENAMETOOLONG: .nameTooLong
    case ENOSPC, EDQUOT: .outOfSpace
    default: .other(code)
    }
  }

  /// exFAT and FAT32 can't rename exclusively, and checking before a plain rename lets
  /// two batches replace each other's copies there. So on those, an exclusive create
  /// claims the name first, and the rename then replaces only that placeholder.
  static func renameExclusively(_ from: String, to target: String) -> Int32 {
    if renamex_np(from, target, UInt32(RENAME_EXCL)) == 0 { return 0 }
    guard errno == ENOTSUP else { return -1 }
    var info = stat()
    guard lstat(from, &info) == 0 else { return -1 }
    let isFolder = info.st_mode & S_IFMT == S_IFDIR
    guard claimPlaceholder(at: target, isFolder: isFolder) else { return -1 }
    if rename(from, target) == 0 { return 0 }
    let code = errno
    // The placeholder is this copy's own, so removing it can't remove anything else.
    if (isFolder ? rmdir(target) : unlink(target)) != 0 {
      let removal = errno
      log.error("Couldn't remove a name placeholder: errno \(removal, privacy: .public)")
    }
    errno = code
    return -1
  }

  /// Creates an empty item at `target`, failing with `EEXIST` if anything is there.
  /// A rename can replace an empty folder with a folder, or a file with a file or link.
  private static func claimPlaceholder(at target: String, isFolder: Bool) -> Bool {
    if isFolder {
      return mkdir(target, 0o700) == 0
    }
    let descriptor = open(target, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW, 0o600)
    guard descriptor >= 0 else { return false }
    close(descriptor)
    return true
  }

  /// Removes what a failed copy left under its hidden name. That name belonged to this
  /// copy alone, so nothing else can be removed by mistake.
  private func removePartialCopy(_ temporary: String) {
    var info = stat()
    guard lstat(temporary, &info) == 0 else { return }
    Self.makeRemovable(temporary)
    do {
      try FileManager.default.removeItem(atPath: temporary)
    } catch {
      Self.log.error(
        "Couldn't remove a partial copy: \(String(describing: error), privacy: .private)")
    }
  }

  // MARK: Helpers

  private func failure(_ code: Int32, at path: String) -> CopyFailure {
    CopyFailure(errno: code, path: path, home: home)
  }

  /// A package such as an app is named like a file, by its extension. If the check
  /// fails, the item is named like a plain folder, which only changes where a number
  /// goes.
  private func isPackage(_ url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
  }

  /// Whether a path sits in a folder whose access macOS privacy settings decide, so
  /// the message can point at Privacy & Security › Files & Folders.
  static func isProtectedFolder(_ path: String, home: String) -> Bool {
    let roots =
      ["Desktop", "Documents", "Downloads", "Library/Mobile Documents"].map { home + "/" + $0 }
      + ["/Volumes"]
    return roots.contains { path == $0 || path.hasPrefix($0 + "/") }
  }

  /// False for a cloud placeholder: an iCloud item that isn't downloaded, or any File
  /// Provider item whose contents aren't on this Mac. Copying one would download it,
  /// which can stall a batch.
  public static func isDownloadedLocally(_ url: URL) -> Bool {
    var info = stat()
    if lstat(url.path(percentEncoded: false), &info) == 0,
      info.st_flags & UInt32(SF_DATALESS) != 0
    {
      return false
    }
    let status = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
      .ubiquitousItemDownloadingStatus
    return status != .notDownloaded
  }

  private static func withoutTrailingSlash(_ path: String) -> String {
    var path = path
    while path.count > 1, path.hasSuffix("/") {
      path.removeLast()
    }
    return path
  }
}

/// A file's identity on disk, which two spellings of one path share.
struct FileID: Hashable {
  let device: Int32
  let inode: UInt64

  init(_ info: stat) {
    device = info.st_dev
    inode = info.st_ino
  }
}
