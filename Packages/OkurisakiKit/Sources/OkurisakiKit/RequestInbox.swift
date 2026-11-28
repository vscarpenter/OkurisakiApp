import Foundation

/// The folder where the extension leaves requests for the host to pick up.
///
/// Each request lives in `<id>.json`. The host builds that name from a parsed UUID,
/// never from text in the URL, so a crafted URL can't point it at another file.
///
/// ```swift
/// let inbox = RequestInbox(folder: containerURL.appending(path: "Requests"))
/// try inbox.write(request)               // in the extension
/// let request = try inbox.take(id: id)   // in the host
/// ```
public struct RequestInbox: Sendable {
  /// A request for 1,000 items is well under 1 MB, so a bigger file isn't a request.
  public static let defaultMaxFileSize = 16 * 1024 * 1024

  public let folder: URL
  public let maxFileSize: Int

  public init(folder: URL, maxFileSize: Int = defaultMaxFileSize) {
    self.folder = folder
    self.maxFileSize = maxFileSize
  }

  /// Saves the request atomically, so the host never reads half a file.
  @discardableResult
  public func write(_ request: SendRequest) throws -> URL {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = fileURL(for: request.id)
    try request.jsonData().write(to: file, options: .atomic)
    return file
  }

  /// Reads the request, then deletes its file, so each request runs at most once.
  ///
  /// Anyone who can write to the group container can leave files here, so the inbox
  /// accepts only a regular file directly inside a real folder, under the size limit,
  /// holding the ID its name promises. It opens the folder and the file without
  /// following symbolic links, and checks the file it opened, so nothing can be
  /// swapped in between the check and the read. The file goes even when it fails to
  /// decode, because a bad request should never get a second chance.
  public func take(id: UUID) throws -> SendRequest {
    guard let directory = try openFolder() else { throw RequestInboxError.notFound(id) }
    defer { close(directory) }
    let name = fileName(for: id)
    let data = try readRegularFile(named: name, in: directory, id: id)
    guard unlinkat(directory, name, 0) == 0 else { throw lastPOSIXError() }
    let request = try SendRequest.decode(from: data)
    guard request.id == id else { throw RequestInboxError.idMismatch(id) }
    return request
  }

  /// Opens the inbox folder without following a symbolic link, or returns nil when it
  /// doesn't exist yet.
  private func openFolder() throws -> Int32? {
    // The file system form drops the trailing slash. With it, open() follows a
    // symbolic link at the last component even with O_NOFOLLOW.
    // errno is captured inside the closure, before anything else can overwrite it.
    let opened: (descriptor: Int32, error: Int32)? = folder.withUnsafeFileSystemRepresentation {
      path in
      path.map { (open($0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW), errno) }
    }
    guard let (directory, openError) = opened else { throw RequestInboxError.unsafeInbox }
    guard directory >= 0 else {
      switch openError {
      case ENOENT: return nil
      case ELOOP, ENOTDIR: throw RequestInboxError.unsafeInbox
      default: throw POSIXError(POSIXErrorCode(rawValue: openError) ?? .EIO)
      }
    }
    return directory
  }

  /// Removes what should never run: anything that isn't a regular file, request files
  /// older than `maxAge`, and files over the size limit. A folder goes only when it's
  /// empty. It works inside the opened folder and never follows a symbolic link, so it
  /// can't remove anything outside the inbox.
  ///
  /// - Returns: How many entries it removed.
  @discardableResult
  public func sweep(now: Date, maxAge: TimeInterval = RequestValidator.defaultMaxAge) throws
    -> Int
  {
    guard let directory = try openFolder() else { return 0 }
    defer { close(directory) }
    var removed = 0
    for name in try entryNames(in: directory) {
      var info = stat()
      guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
      let removal: Int32? =
        switch info.st_mode & S_IFMT {
        case S_IFREG:
          isExpiredOrOversized(info, now: now, maxAge: maxAge) ? unlinkat(directory, name, 0) : nil
        case S_IFDIR:
          // Fails on a folder with anything in it, which stays.
          unlinkat(directory, name, AT_REMOVEDIR)
        default:
          unlinkat(directory, name, 0)
        }
      if removal == 0 {
        removed += 1
      }
    }
    return removed
  }

  private func isExpiredOrOversized(_ info: stat, now: Date, maxAge: TimeInterval) -> Bool {
    let modified =
      TimeInterval(info.st_mtimespec.tv_sec) + TimeInterval(info.st_mtimespec.tv_nsec) / 1e9
    return info.st_size > maxFileSize || now.timeIntervalSince1970 - modified > maxAge
  }

  /// The raw names in the opened folder, as C strings, so a name that isn't valid UTF-8
  /// can still be removed.
  private func entryNames(in directory: Int32) throws -> [[CChar]] {
    let copy = dup(directory)
    guard copy >= 0, let listing = fdopendir(copy) else {
      if copy >= 0 { close(copy) }
      throw lastPOSIXError()
    }
    defer { closedir(listing) }
    var names: [[CChar]] = []
    while let entry = readdir(listing) {
      var name = withUnsafeBytes(of: entry.pointee.d_name) { raw in
        Array(raw.prefix(Int(entry.pointee.d_namlen))).map { CChar(bitPattern: $0) }
      }
      guard name != [0x2E], name != [0x2E, 0x2E] else { continue }
      name.append(0)
      names.append(name)
    }
    return names
  }

  private func readRegularFile(named name: String, in directory: Int32, id: UUID) throws -> Data {
    // O_NONBLOCK keeps a named pipe at this path from blocking the open.
    let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
    guard descriptor >= 0 else {
      switch errno {
      case ENOENT: throw RequestInboxError.notFound(id)
      case ELOOP: throw RequestInboxError.notARegularFile(id)
      default: throw lastPOSIXError()
      }
    }
    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    var info = stat()
    guard fstat(descriptor, &info) == 0 else { throw lastPOSIXError() }
    guard info.st_mode & S_IFMT == S_IFREG else { throw RequestInboxError.notARegularFile(id) }
    guard info.st_size <= maxFileSize else { throw RequestInboxError.tooLarge(id) }
    // The file could grow after fstat, so the read stops one byte past the limit.
    let data = try handle.read(upToCount: maxFileSize + 1) ?? Data()
    guard data.count <= maxFileSize else { throw RequestInboxError.tooLarge(id) }
    return data
  }

  private func fileName(for id: UUID) -> String {
    "\(id.uuidString).json"
  }

  private func fileURL(for id: UUID) -> URL {
    folder.appending(path: fileName(for: id), directoryHint: .notDirectory)
  }

  private func lastPOSIXError() -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
  }
}

/// Why the inbox couldn't hand over a request.
public enum RequestInboxError: Error, Equatable {
  /// No file exists for this ID. It already ran, or it never existed.
  case notFound(UUID)
  /// Something other than a regular file, such as a symbolic link, sits at the path.
  case notARegularFile(UUID)
  /// The file is larger than the inbox's size limit.
  case tooLarge(UUID)
  /// The file holds a different request than its name says.
  case idMismatch(UUID)
  /// The inbox folder is a symbolic link or isn't a folder.
  case unsafeInbox
}
