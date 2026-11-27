import Foundation
import Testing

@testable import OkurisakiKit

// A class, so each test's temporary folder is removed in deinit.
final class DestinationLibraryTests {
  private let root: URL
  private let file: URL

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "OkurisakiKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    file = root.appending(path: DestinationStore.fileName)
  }

  deinit {
    // One test makes the folder read-only, which would block the cleanup.
    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
    try? FileManager.default.removeItem(at: root)
  }

  private func bytes(of url: URL) throws -> Data {
    try Data(contentsOf: url)
  }

  private func writeCorruptFile() throws {
    try Data("not json".utf8).write(to: file)
  }

  @Test("Update saves the change")
  func updateSavesTheChange() throws {
    var library = DestinationLibrary(file: file)

    let changed = try library.update { $0.add(folderAt: "/Users/me/Inbox") }

    #expect(changed)
    #expect(library.store.destinations.map(\.label) == ["Inbox"])
    #expect(try DestinationStore.load(from: file) == library.store)
  }

  @Test("After a failed load, update changes and writes nothing")
  func updateAfterFailedLoadWritesNothing() throws {
    try writeCorruptFile()
    var library = DestinationLibrary(file: file)

    let changed = try library.update { $0.add(folderAt: "/Users/me/Inbox") }

    #expect(library.loadError == .unreadable)
    #expect(!changed)
    #expect(library.store.destinations.isEmpty)
    #expect(try bytes(of: file) == Data("not json".utf8))
  }

  @Test("An update that changes nothing leaves the file untouched")
  func updateWithNoChangeLeavesFileUntouched() throws {
    // Compact JSON, unlike what save writes, so a rewrite would show.
    let compact = Data(
      #"{"version":1,"destinations":[{"id":"0B9D3C1A-6E2F-4A7B-8C5D-1E0F2A3B4C5D","label":"Inbox","path":"/Users/me/Inbox"}]}"#
        .utf8)
    try compact.write(to: file)
    var library = DestinationLibrary(file: file)
    let id = try #require(library.store.destinations.first).id

    let changed = try library.update { $0.rename(id, to: "Inbox") }

    #expect(!changed)
    #expect(try bytes(of: file) == compact)
  }

  @Test("A failed save throws and keeps the store matching the file")
  func failedSaveKeepsStoreMatchingFile() throws {
    var library = DestinationLibrary(file: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: root.path)

    #expect(throws: (any Error).self) {
      try library.update { $0.add(folderAt: "/Users/me/Inbox") }
    }
    #expect(library.store.destinations.isEmpty)
  }

  @Test("Start Fresh keeps the unreadable file under a new name and starts empty")
  func startFreshSetsTheOldFileAside() throws {
    try writeCorruptFile()
    var library = DestinationLibrary(file: file)

    let kept = try #require(try library.startFresh(now: Date(timeIntervalSince1970: 1_800_000_000)))

    #expect(kept.lastPathComponent == "destinations-unreadable-2027-01-15T08-00-00Z.json")
    #expect(try bytes(of: kept) == Data("not json".utf8))
    #expect(!FileManager.default.fileExists(atPath: file.path))
    #expect(library.loadError == nil)
    #expect(library.store.destinations.isEmpty)
  }

  @Test("Start Fresh after the file vanished throws, then loads an empty list")
  func startFreshAfterFileVanishedRecovers() throws {
    try writeCorruptFile()
    var library = DestinationLibrary(file: file)
    try FileManager.default.removeItem(at: file)

    #expect(throws: (any Error).self) {
      try library.startFresh(now: .now)
    }
    #expect(library.loadError == nil)
  }

  @Test("Start Fresh does nothing when the file loaded")
  func startFreshAfterGoodLoadDoesNothing() throws {
    var library = DestinationLibrary(file: file)
    try library.update { $0.add(folderAt: "/Users/me/Inbox") }

    let kept = try library.startFresh(now: .now)

    #expect(kept == nil)
    #expect(library.store.destinations.count == 1)
  }
}
