import Foundation
import Testing

@testable import CopyEngine

/// Copies that meet permissions, locks, and access control lists, on either end.
///
/// Locked items and some ACLs block deleting a folder, so `deinit` clears them before
/// it removes the temporary folder.
final class CopyPermissionTests {
  private let root: URL
  private let sources: URL
  private let destination: URL

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "CopyPermissionTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    sources = root.appending(path: "Sources", directoryHint: .isDirectory)
    destination = root.appending(path: "Destination", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
  }

  deinit {
    let path = root.path(percentEncoded: false)
    // None of these follow symbolic links.
    try? Self.run("/usr/bin/chflags", ["-R", "nouchg", path])
    try? Self.run("/bin/chmod", ["-R", "-N", path])
    try? Self.run("/bin/chmod", ["-R", "u+rwx", path])
    try? FileManager.default.removeItem(at: root)
  }

  // MARK: The destination

  @Test("A destination without write permission fails the whole batch")
  func unwritableDestinationFailsTheBatch() async throws {
    let file = try makeFile("report.pdf", in: sources)
    try setPermissions(0o555, of: destination)

    let report = await copy([file])

    #expect(report.problem == .noPermission)
    #expect(try entries(destination).isEmpty)
  }

  @Test("A locked destination is reported as not permitted, with no privacy hint")
  func lockedDestinationIsNotPermitted() async throws {
    let file = try makeFile("report.pdf", in: sources)
    try lock(destination)

    let report = await copy([file])

    #expect(report.problem == .notPermitted(protectedFolder: false))
  }

  // MARK: Unreadable items

  @Test("An unreadable file fails, and the rest of the batch copies")
  func unreadableSourceFailsAndTheRestCopy() async throws {
    let locked = try makeFile("locked.txt", in: sources)
    let readable = try makeFile("readable.txt", in: sources)
    try setPermissions(0o000, of: locked)

    let report = await copy([locked, readable])

    #expect(report.itemCount == 2)
    #expect(report.failed == [FailedItem(source: paths([locked])[0], reason: .noPermission)])
    #expect(report.copied.map(\.copy.lastPathComponent) == ["readable.txt"])
    #expect(try entries(destination) == ["readable.txt"])
  }

  @Test("A folder that fails partway leaves nothing behind")
  func folderWithUnreadableFileLeavesNothingBehind() async throws {
    let folder = try makeFolder("Folder", in: sources)
    try makeFile("a.txt", in: folder)
    let locked = try makeFile("b.txt", in: folder)
    try makeFile("c.txt", in: folder)
    try setPermissions(0o000, of: locked)

    let report = await copy([folder])

    #expect(report.failed.map(\.reason) == [.noPermission])
    #expect(try entries(destination).isEmpty)
  }

  @Test("A folder of locked files that fails partway still leaves nothing behind")
  func folderOfLockedFilesThatFailsLeavesNothingBehind() async throws {
    let folder = try makeFolder("Mixed", in: sources)
    for number in 1...10 {
      try lock(try makeFile("locked \(number).txt", in: folder))
    }
    try setPermissions(0o000, of: try makeFile("unreadable.txt", in: folder))

    let report = await copy([folder])

    #expect(report.failed.map(\.reason) == [.noPermission])
    #expect(try entries(destination).isEmpty)
  }

  // MARK: Locks, ACLs, and read-only folders

  @Test("A locked file copies, and the copy stays locked")
  func lockedFileCopiesAndStaysLocked() async throws {
    let file = try makeFile("locked.pdf", in: sources)
    try lock(file)

    let report = await copy([file])

    #expect(report.failed.isEmpty, "\(report.failed)")
    #expect(try entries(destination) == ["locked.pdf"])
    #expect(try isLocked(destination.appending(path: "locked.pdf")))
    #expect(try isLocked(file))
  }

  @Test("A locked folder copies whole, and the copy stays locked")
  func lockedFolderCopiesAndStaysLocked() async throws {
    let folder = try makeFolder("Locked", in: sources)
    try makeFile("inside.txt", in: folder)
    try lock(folder)

    let report = await copy([folder])

    #expect(report.failed.isEmpty, "\(report.failed)")
    #expect(try entries(destination) == ["Locked"])
    let copy = destination.appending(path: "Locked", directoryHint: .isDirectory)
    #expect(try entries(copy) == ["inside.txt"])
    #expect(try isLocked(copy))
    #expect(try isLocked(folder))
  }

  /// Desktop, Documents, and Downloads carry this ACL, so sending one of them whole
  /// meets it.
  @Test("A folder whose ACL denies deleting it copies, and the copy keeps the ACL")
  func folderThatDeniesDeleteCopies() async throws {
    let folder = try makeFolder("Shared", in: sources)
    try makeFile("inside.txt", in: folder)
    try Self.run("/bin/chmod", ["+a", "everyone deny delete", folder.path(percentEncoded: false)])
    let expected = try #require(accessControlList(of: folder))

    let report = await copy([folder])

    #expect(report.failed.isEmpty, "\(report.failed)")
    #expect(try entries(destination) == ["Shared"])
    #expect(accessControlList(of: destination.appending(path: "Shared")) == expected)
  }

  @Test("A read-only folder, or one that holds a read-only folder, copies with its permissions")
  func readOnlyFoldersCopy() async throws {
    let readOnly = try makeFolder("Read Only", in: sources)
    try makeFile("a.txt", in: readOnly)
    let outer = try makeFolder("Outer", in: sources)
    let inner = try makeFolder("Inner", in: outer)
    try makeFile("b.txt", in: inner)
    try setPermissions(0o555, of: readOnly)
    try setPermissions(0o555, of: inner)

    let report = await copy([readOnly, outer])

    #expect(report.failed.isEmpty, "\(report.failed)")
    #expect(try entries(destination) == ["Outer", "Read Only"])
    #expect(try permissions(of: destination.appending(path: "Read Only")) == 0o555)
    #expect(try permissions(of: destination.appending(path: "Outer/Inner")) == 0o555)
    #expect(try entries(destination.appending(path: "Outer/Inner")) == ["b.txt"])
  }

  // MARK: Helpers

  @discardableResult
  private func makeFile(_ name: String, in folder: URL) throws -> URL {
    let file = folder.appending(path: name, directoryHint: .notDirectory)
    try Data("data".utf8).write(to: file)
    return file
  }

  private func makeFolder(_ name: String, in folder: URL) throws -> URL {
    let made = folder.appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
    return made
  }

  /// Every entry, hidden ones included, so a leftover temporary copy shows up.
  private func entries(_ folder: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
      .sorted()
  }

  private func paths(_ items: [URL]) -> [String] {
    items.map { $0.path(percentEncoded: false) }
  }

  private func copy(_ items: [URL]) async -> CopyReport {
    await CopyEngine().copy(paths(items), into: destination)
  }

  private func lock(_ item: URL) throws {
    try FileManager.default.setAttributes(
      [.immutable: true], ofItemAtPath: item.path(percentEncoded: false))
  }

  private func isLocked(_ item: URL) throws -> Bool {
    let attributes = try FileManager.default.attributesOfItem(
      atPath: item.path(percentEncoded: false))
    return attributes[.immutable] as? Bool == true
  }

  private func setPermissions(_ mode: Int, of item: URL) throws {
    try FileManager.default.setAttributes(
      [.posixPermissions: mode], ofItemAtPath: item.path(percentEncoded: false))
  }

  private func permissions(of item: URL) throws -> Int? {
    try FileManager.default.attributesOfItem(atPath: item.path(percentEncoded: false))[
      .posixPermissions] as? Int
  }

  /// The item's ACL as text, or nil when it has none.
  private func accessControlList(of item: URL) -> String? {
    guard let acl = acl_get_link_np(item.path(percentEncoded: false), ACL_TYPE_EXTENDED) else {
      return nil
    }
    defer { acl_free(UnsafeMutableRawPointer(acl)) }
    guard let text = acl_to_text(acl, nil) else { return nil }
    defer { acl_free(UnsafeMutableRawPointer(text)) }
    return String(cString: text)
  }

  private static func run(_ tool: String, _ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(filePath: tool)
    process.arguments = arguments
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw CocoaError(
        .executableLoad, userInfo: [NSLocalizedDescriptionKey: "\(tool) \(arguments) failed"])
    }
  }
}
