import Foundation
import Testing

@testable import OkurisakiKit

// A class, so each test's temporary folder is removed in deinit. Swift Testing makes a
// fresh instance for every test, so no state carries between them.
final class DestinationStoreTests {
  private let root: URL
  private let file: URL

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "OkurisakiKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    file = root.appending(path: DestinationStore.fileName)
  }

  deinit {
    try? FileManager.default.removeItem(at: root)
  }

  /// A store holding Inbox, Archive, and Photos, in that order.
  private func makeStore() -> DestinationStore {
    var store = DestinationStore()
    store.add(folderAt: "/Users/me/Inbox")
    store.add(folderAt: "/Users/me/Archive")
    store.add(folderAt: "/Volumes/Backup/Photos")
    return store
  }

  private func labels(_ store: DestinationStore) -> [String] {
    store.destinations.map(\.label)
  }

  private func id(of label: String, in store: DestinationStore) throws -> UUID {
    try #require(store.destinations.first { $0.label == label }).id
  }

  // MARK: Editing

  @Test("Add appends a folder, labeled with its name")
  func addAppendsFolderWithItsNameAsLabel() throws {
    var store = DestinationStore()
    let bookmark = Data([1, 2, 3])

    let id = store.add(folderAt: "/Users/me/Inbox/", bookmark: bookmark)

    let destination = try #require(store.destinations.first)
    #expect(store.destinations.count == 1)
    #expect(destination.id == id)
    #expect(destination.label == "Inbox")
    // The trailing slash Finder adds to folder paths is dropped.
    #expect(destination.path == "/Users/me/Inbox")
    #expect(destination.bookmark == bookmark)
  }

  @Test("Add uses a given label, trimmed")
  func addUsesGivenLabel() {
    var store = DestinationStore()

    store.add(folderAt: "/Users/me/Inbox", label: "  To Read ")

    #expect(labels(store) == ["To Read"])
  }

  // A folder's name can be only spaces. Its label still can't be blank, or the file
  // would fail to load.
  @Test("A folder with a blank name gets its path as a label, and the file still loads")
  func addOfBlankNamedFolderStillLoads() throws {
    var store = DestinationStore()
    store.add(folderAt: "/Users/me/ ", label: " ")

    try store.save(to: file)

    #expect(try DestinationStore.load(from: file).destinations.map(\.label) == ["/Users/me/ "])
  }

  @Test("Adding a listed folder returns its existing ID and adds nothing")
  func addOfListedFolderReturnsExistingIDAndAddsNothing() {
    var store = DestinationStore()
    let first = store.add(folderAt: "/Users/me/Inbox", label: "Inbox")

    let second = store.add(folderAt: "/Users/me/Inbox/", label: "Other")

    #expect(second == first)
    #expect(labels(store) == ["Inbox"])
  }

  @Test("Rename trims whitespace")
  func renameTrimsWhitespace() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)

    store.rename(inbox, to: "  To Read \n")

    #expect(labels(store) == ["To Read", "Archive", "Photos"])
  }

  @Test("Renaming to blank keeps the old label")
  func renameToBlankKeepsOldLabel() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)

    store.rename(inbox, to: "   ")

    #expect(labels(store) == ["Inbox", "Archive", "Photos"])
  }

  @Test("Move puts destinations before another one, or at the end")
  func moveReordersDestinations() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)
    let photos = try id(of: "Photos", in: store)

    store.move([photos], before: inbox)
    #expect(labels(store) == ["Photos", "Inbox", "Archive"])

    store.move([photos, inbox], before: nil)
    #expect(labels(store) == ["Archive", "Photos", "Inbox"])
  }

  @Test("Move keeps the list's order, not the order of the IDs given")
  func moveKeepsListOrderOfMovedItems() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)
    let photos = try id(of: "Photos", in: store)

    store.move([photos, inbox], before: nil)

    #expect(labels(store) == ["Archive", "Inbox", "Photos"])
  }

  // A listed folder dragged in from Finder comes back with its own ID. Dropped just
  // above its own row, it asks to move before itself.
  @Test("Moving items before one of themselves leaves them in place")
  func moveBeforeAMovedItemLeavesItInPlace() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)
    let archive = try id(of: "Archive", in: store)

    store.move([inbox], before: inbox)
    #expect(labels(store) == ["Inbox", "Archive", "Photos"])

    store.move([inbox, archive], before: archive)
    #expect(labels(store) == ["Inbox", "Archive", "Photos"])
  }

  @Test("Shift moves one step and stops at the edges")
  func shiftMovesOneStepAndStopsAtTheEdges() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)

    store.shift(inbox, by: 1)
    #expect(labels(store) == ["Archive", "Inbox", "Photos"])

    store.shift(inbox, by: 1)
    store.shift(inbox, by: 1)
    #expect(labels(store) == ["Archive", "Photos", "Inbox"])

    store.shift(inbox, by: -1)
    store.shift(inbox, by: -1)
    store.shift(inbox, by: -1)
    #expect(labels(store) == ["Inbox", "Archive", "Photos"])
  }

  @Test("Remove drops only the given IDs")
  func removeDropsOnlyTheGivenIDs() throws {
    var store = makeStore()
    let inbox = try id(of: "Inbox", in: store)
    let photos = try id(of: "Photos", in: store)

    store.remove([inbox, photos, UUID()])

    #expect(labels(store) == ["Archive"])
  }

  // MARK: The file

  @Test("Save then load returns the same store")
  func saveThenLoadRoundTrips() throws {
    var store = makeStore()
    store.relocate(try id(of: "Archive", in: store), to: "/Users/me/Old", bookmark: Data([9]))

    try store.save(to: file)
    let loaded = try DestinationStore.load(from: file)

    #expect(loaded == store)
  }

  @Test("Loading a missing file returns an empty store")
  func loadOfMissingFileReturnsEmptyStore() throws {
    let loaded = try DestinationStore.load(from: file)

    #expect(loaded.destinations.isEmpty)
  }

  @Test("Loading a file from a future version throws unsupportedVersion")
  func loadOfFutureVersionThrowsUnsupportedVersion() throws {
    try Data(#"{"version": 2, "destinations": []}"#.utf8).write(to: file)

    #expect(throws: DestinationStoreError.unsupportedVersion(2)) {
      try DestinationStore.load(from: file)
    }
  }

  @Test("Loading a corrupt file throws unreadable")
  func loadOfCorruptFileThrowsUnreadable() throws {
    try Data("not json".utf8).write(to: file)

    #expect(throws: DestinationStoreError.unreadable) {
      try DestinationStore.load(from: file)
    }
  }

  // MARK: Version 1 format

  // Later versions promise to read this file, so these two tests pin its layout. A
  // round trip alone would pass even if a key were renamed on both sides.
  private static let versionOneID = UUID(uuidString: "0B9D3C1A-6E2F-4A7B-8C5D-1E0F2A3B4C5D")!
  private static let versionOneEntry = [
    "id": versionOneID.uuidString, "label": "To Read", "path": "/Users/me/Inbox",
    "bookmark": "AQID",
  ]
  private static let versionOneDestination = Destination(
    id: versionOneID, label: "To Read", path: "/Users/me/Inbox", bookmark: Data([1, 2, 3]))

  @Test("Load reads a version 1 file")
  func loadReadsVersionOneFormat() throws {
    let json: [String: Any] = ["version": 1, "destinations": [Self.versionOneEntry]]
    try JSONSerialization.data(withJSONObject: json).write(to: file)

    let loaded = try DestinationStore.load(from: file)

    #expect(loaded.destinations == [Self.versionOneDestination])
  }

  @Test("Save writes the version 1 format")
  func saveWritesVersionOneFormat() throws {
    try DestinationStore(destinations: [Self.versionOneDestination]).save(to: file)

    let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
    let file = try #require(saved)
    #expect(file.keys.sorted() == ["destinations", "version"])
    #expect(file["version"] as? Int == 1)
    #expect(file["destinations"] as? [[String: String]] == [Self.versionOneEntry])
  }

  // Only Okurisaki writes this file, so any of these means it came from somewhere else.
  // Duplicate IDs would also break the settings list and the menu's mapping.
  @Test(
    "Loading a file that breaks the format's rules throws unreadable",
    arguments: [
      ("duplicate IDs", [Self.versionOneEntry, Self.versionOneEntry], 1),
      ("a relative path", [Self.versionOneEntry.merging(["path": "Inbox"]) { $1 }], 1),
      ("a blank label", [Self.versionOneEntry.merging(["label": " "]) { $1 }], 1),
      ("version 0", [], 0),
    ])
  func loadOfInvalidFileThrowsUnreadable(
    problem: String, destinations: [[String: String]], version: Int
  ) throws {
    let json: [String: Any] = ["version": version, "destinations": destinations]
    try JSONSerialization.data(withJSONObject: json).write(to: file)

    #expect(throws: DestinationStoreError.unreadable, "\(problem)") {
      try DestinationStore.load(from: file)
    }
  }
}
