import Foundation
import Testing

@testable import OkurisakiKit

// A class, so each test's temporary folder is removed in deinit. Swift Testing makes a
// fresh instance for every test, so no state carries between them.
final class RequestInboxTests {
  private let root: URL
  private let inbox: RequestInbox

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "OkurisakiKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    // The inbox folder itself doesn't exist yet. Writing has to create it.
    inbox = RequestInbox(folder: root.appending(path: "Requests", directoryHint: .isDirectory))
  }

  deinit {
    try? FileManager.default.removeItem(at: root)
  }

  private func makeRequest() -> SendRequest {
    SendRequest(
      id: UUID(),
      createdAt: Date(timeIntervalSince1970: 1_800_000_000),
      destinationID: UUID(),
      sources: ["/Users/me/Desktop/report.pdf"]
    )
  }

  @Test("Write creates <uuid>.json in the inbox folder")
  func writeCreatesFileNamedForTheID() throws {
    let request = makeRequest()

    let file = try inbox.write(request)

    #expect(file.lastPathComponent == "\(request.id.uuidString).json")
    #expect(
      file.deletingLastPathComponent().standardizedFileURL == inbox.folder.standardizedFileURL)
    #expect(FileManager.default.fileExists(atPath: file.path))
  }

  @Test("Take returns the stored request and deletes its file")
  func takeReturnsRequestAndDeletesFile() throws {
    let request = makeRequest()
    let file = try inbox.write(request)

    let taken = try inbox.take(id: request.id)

    #expect(taken == request)
    #expect(!FileManager.default.fileExists(atPath: file.path))
  }

  @Test("Take throws notFound when the file is missing")
  func takeThrowsWhenMissing() {
    let id = UUID()

    #expect(throws: RequestInboxError.notFound(id)) {
      try inbox.take(id: id)
    }
  }

  @Test("Take throws notFound when the same request is taken twice")
  func takeRejectsReplay() throws {
    let request = makeRequest()
    try inbox.write(request)
    _ = try inbox.take(id: request.id)

    #expect(throws: RequestInboxError.notFound(request.id)) {
      try inbox.take(id: request.id)
    }
  }

  @Test("Take throws notARegularFile for a folder at the request's path")
  func takeRejectsFolderAtPath() throws {
    let id = UUID()
    try FileManager.default.createDirectory(
      at: inbox.folder.appending(path: "\(id.uuidString).json", directoryHint: .isDirectory),
      withIntermediateDirectories: true)

    #expect(throws: RequestInboxError.notARegularFile(id)) {
      try inbox.take(id: id)
    }
  }

  @Test("Take throws idMismatch when the file's ID differs from its name")
  func takeRejectsMismatchedID() throws {
    let request = makeRequest()
    try FileManager.default.createDirectory(at: inbox.folder, withIntermediateDirectories: true)
    let otherID = UUID()
    try request.jsonData().write(to: inbox.folder.appending(path: "\(otherID.uuidString).json"))

    #expect(throws: RequestInboxError.idMismatch(otherID)) {
      try inbox.take(id: otherID)
    }
  }

  @Test("Take throws notARegularFile for a symbolic link and leaves its target alone")
  func takeRejectsSymbolicLink() throws {
    let request = makeRequest()
    let target = root.appending(path: "elsewhere.json")
    try request.jsonData().write(to: target)
    try FileManager.default.createDirectory(at: inbox.folder, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(
      at: inbox.folder.appending(path: "\(request.id.uuidString).json"),
      withDestinationURL: target)

    #expect(throws: RequestInboxError.notARegularFile(request.id)) {
      try inbox.take(id: request.id)
    }
    #expect(FileManager.default.fileExists(atPath: target.path(percentEncoded: false)))
  }

  @Test("Take throws unsafeInbox when the inbox folder is a symbolic link")
  func takeRejectsLinkedInbox() throws {
    let elsewhere = RequestInbox(
      folder: root.appending(path: "Elsewhere", directoryHint: .isDirectory))
    let request = makeRequest()
    let file = try elsewhere.write(request)
    try FileManager.default.createSymbolicLink(
      at: inbox.folder, withDestinationURL: elsewhere.folder)

    #expect(throws: RequestInboxError.unsafeInbox) {
      try inbox.take(id: request.id)
    }
    #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
  }

  @Test("Take throws tooLarge for a file over the size limit")
  func takeRejectsOversizedFile() throws {
    let small = RequestInbox(folder: inbox.folder, maxFileSize: 64)
    let request = makeRequest()
    try small.write(request)

    #expect(throws: RequestInboxError.tooLarge(request.id)) {
      try small.take(id: request.id)
    }
  }

  @Test("Take deletes a file that fails to decode")
  func takeDeletesUndecodableFile() throws {
    let id = UUID()
    try FileManager.default.createDirectory(at: inbox.folder, withIntermediateDirectories: true)
    let file = inbox.folder.appending(path: "\(id.uuidString).json")
    try Data("not a request".utf8).write(to: file)

    #expect(throws: DecodingError.self) {
      try inbox.take(id: id)
    }
    #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
  }

  // MARK: Sweep

  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  /// A request file in the inbox, last changed `age` seconds before `now`.
  @discardableResult
  private func makeEntry(_ name: String, age: TimeInterval, size: Int = 10) throws -> URL {
    try FileManager.default.createDirectory(at: inbox.folder, withIntermediateDirectories: true)
    let file = inbox.folder.appending(path: name, directoryHint: .notDirectory)
    try Data(repeating: 0x7B, count: size).write(to: file)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-age)],
      ofItemAtPath: file.path(percentEncoded: false))
    return file
  }

  private func inboxEntries() throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: inbox.folder.path(percentEncoded: false))
      .sorted()
  }

  @Test("Sweep removes request files older than the maximum age")
  func sweepRemovesExpiredRequests() throws {
    try makeEntry("\(UUID().uuidString).json", age: 11 * 60)
    try makeEntry("junk.txt", age: 60 * 60)

    let removed = try inbox.sweep(now: now, maxAge: 10 * 60)

    #expect(removed == 2)
    #expect(try inboxEntries().isEmpty)
  }

  @Test("Sweep keeps request files that could still run")
  func sweepKeepsFreshRequests() throws {
    let name = "\(UUID().uuidString).json"
    try makeEntry(name, age: 60)

    let removed = try inbox.sweep(now: now, maxAge: 10 * 60)

    #expect(removed == 0)
    #expect(try inboxEntries() == [name])
  }

  @Test("Sweep removes symbolic links and leaves what they point at")
  func sweepRemovesLinksWithoutFollowingThem() throws {
    try FileManager.default.createDirectory(at: inbox.folder, withIntermediateDirectories: true)
    let outsideFile = root.appending(path: "outside.json")
    try Data("keep".utf8).write(to: outsideFile)
    let outsideFolder = root.appending(path: "Outside", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: outsideFolder, withIntermediateDirectories: true)
    try Data("keep".utf8).write(to: outsideFolder.appending(path: "inside.json"))
    let manager = FileManager.default
    try manager.createSymbolicLink(
      atPath: inbox.folder.appending(path: "file.json").path(percentEncoded: false),
      withDestinationPath: outsideFile.path(percentEncoded: false))
    try manager.createSymbolicLink(
      atPath: inbox.folder.appending(path: "folder").path(percentEncoded: false),
      withDestinationPath: outsideFolder.path(percentEncoded: false))

    let removed = try inbox.sweep(now: now, maxAge: 10 * 60)

    #expect(removed == 2)
    #expect(try inboxEntries().isEmpty)
    #expect(manager.fileExists(atPath: outsideFile.path(percentEncoded: false)))
    #expect(
      manager.fileExists(
        atPath: outsideFolder.appending(path: "inside.json").path(percentEncoded: false)))
  }

  @Test("Sweep removes pipes and empty folders, and leaves a folder with something in it")
  func sweepRemovesPipesAndEmptyFolders() throws {
    try FileManager.default.createDirectory(at: inbox.folder, withIntermediateDirectories: true)
    let folder = inbox.folder.path(percentEncoded: false)
    #expect(mkfifo(folder + "/pipe.json", 0o644) == 0)
    try FileManager.default.createDirectory(
      atPath: folder + "/empty", withIntermediateDirectories: true)
    try FileManager.default.createDirectory(
      atPath: folder + "/full", withIntermediateDirectories: true)
    try Data("x".utf8).write(to: URL(filePath: folder + "/full/inside.json"))

    let removed = try inbox.sweep(now: now, maxAge: 10 * 60)

    #expect(removed == 2)
    #expect(try inboxEntries() == ["full"])
  }

  @Test("Sweep removes a file over the size limit, even a fresh one")
  func sweepRemovesOversizedFiles() throws {
    let small = RequestInbox(folder: inbox.folder, maxFileSize: 16)
    try makeEntry("big.json", age: 5, size: 17)
    try makeEntry("small.json", age: 5, size: 16)

    let removed = try small.sweep(now: now, maxAge: 10 * 60)

    #expect(removed == 1)
    #expect(try inboxEntries() == ["small.json"])
  }

  @Test("Sweep refuses an inbox that's a symbolic link and touches nothing behind it")
  func sweepRefusesALinkedInbox() throws {
    let elsewhere = root.appending(path: "Elsewhere", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
    let old = elsewhere.appending(path: "old.json")
    try Data("keep".utf8).write(to: old)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-3600)],
      ofItemAtPath: old.path(percentEncoded: false))
    // The URL form, because a path ending in a slash can't name a link that's new.
    try FileManager.default.createSymbolicLink(at: inbox.folder, withDestinationURL: elsewhere)

    #expect(throws: RequestInboxError.unsafeInbox) {
      try inbox.sweep(now: now, maxAge: 10 * 60)
    }
    #expect(FileManager.default.fileExists(atPath: old.path(percentEncoded: false)))
  }

  @Test("Sweep does nothing when the inbox doesn't exist yet")
  func sweepOfMissingInboxDoesNothing() throws {
    #expect(try inbox.sweep(now: now, maxAge: 10 * 60) == 0)
  }
}
