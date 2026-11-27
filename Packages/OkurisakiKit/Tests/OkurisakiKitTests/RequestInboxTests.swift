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
}
