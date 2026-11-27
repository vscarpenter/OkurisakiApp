import Foundation
import Testing

@testable import CopyEngine

// A class, so each test's temporary folder is removed in deinit. Swift Testing makes a
// fresh instance for every test, so no state carries between them. Tests that take
// away permissions give them back in a defer, so the folder can still be removed.
final class CopyEngineTests {
  private let root: URL
  private let sources: URL
  private let destination: URL

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "CopyEngineTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    sources = root.appending(path: "Sources", directoryHint: .isDirectory)
    destination = root.appending(path: "Destination", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
  }

  deinit {
    try? FileManager.default.removeItem(at: root)
  }

  // MARK: Helpers

  @discardableResult
  private func makeFile(_ name: String, in folder: URL, contents: String = "data") throws -> URL {
    let file = folder.appending(path: name, directoryHint: .notDirectory)
    try Data(contents.utf8).write(to: file)
    return file
  }

  @discardableResult
  private func makeFolder(_ name: String, in folder: URL) throws -> URL {
    let made = folder.appending(path: name, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
    return made
  }

  /// Every name in the folder, hidden ones too, so a leftover temporary copy shows up.
  private func entries(_ folder: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
      .sorted()
  }

  private func contents(_ file: URL) throws -> String {
    String(decoding: try Data(contentsOf: file), as: UTF8.self)
  }

  private func paths(_ items: [URL]) -> [String] {
    items.map { $0.path(percentEncoded: false) }
  }

  private func copy(
    _ items: [URL], into folder: URL? = nil, engine: CopyEngine = CopyEngine()
  ) async -> CopyReport {
    await engine.copy(paths(items), into: folder ?? destination)
  }

  // MARK: Copying and collisions

  @Test("A file is copied into the destination under its own name")
  func copiesAFile() async throws {
    let file = try makeFile("report.pdf", in: sources, contents: "report")

    let report = await copy([file])

    let copied = destination.appending(path: "report.pdf")
    #expect(report.copied == [CopiedItem(source: file.path(percentEncoded: false), copy: copied)])
    #expect(report.failed.isEmpty)
    #expect(report.problem == nil)
    #expect(report.itemCount == 1)
    #expect(try contents(copied) == "report")
    #expect(try entries(destination) == ["report.pdf"])
    #expect(try contents(file) == "report")
  }

  @Test("A name collision keeps both, with the next free number")
  func nameCollisionKeepsBoth() async throws {
    try makeFile("report.pdf", in: destination, contents: "first")
    try makeFile("report 2.pdf", in: destination, contents: "second")
    let file = try makeFile("report.pdf", in: sources, contents: "new")

    let report = await copy([file])

    #expect(report.copied.map(\.copy.lastPathComponent) == ["report 3.pdf"])
    #expect(try entries(destination) == ["report 2.pdf", "report 3.pdf", "report.pdf"])
    #expect(try contents(destination.appending(path: "report.pdf")) == "first")
    #expect(try contents(destination.appending(path: "report 2.pdf")) == "second")
    #expect(try contents(destination.appending(path: "report 3.pdf")) == "new")
  }

  @Test("A folder or a package that collides keeps both, numbered like Finder")
  func folderAndPackageCollisionsKeepBoth() async throws {
    let folder = try makeFolder("Photos", in: sources)
    try makeFile("new.txt", in: folder)
    let package = try makeFolder("Sample.app", in: sources)
    try makeFile("Info.plist", in: try makeFolder("Contents", in: package))
    try makeFile("old.txt", in: try makeFolder("Photos", in: destination))
    try makeFolder("Sample.app", in: destination)

    let report = await copy([folder, package])

    #expect(report.failed.isEmpty, "\(report.failed)")
    #expect(try entries(destination) == ["Photos", "Photos 2", "Sample 2.app", "Sample.app"])
    #expect(try entries(destination.appending(path: "Photos")) == ["old.txt"])
    #expect(try entries(destination.appending(path: "Photos 2")) == ["new.txt"])
  }

  @Test("A source that's already in the destination gets the next name")
  func sourceAlreadyInDestinationGetsNextName() async throws {
    let file = try makeFile("report.pdf", in: destination, contents: "original")

    let report = await copy([file])

    #expect(report.copied.map(\.copy.lastPathComponent) == ["report 2.pdf"])
    #expect(try contents(destination.appending(path: "report 2.pdf")) == "original")
  }

  @Test("Two batches at once never take the same name")
  func twoBatchesNeverShareAName() async throws {
    let first = try makeFile("report.pdf", in: try makeFolder("One", in: sources))
    let second = try makeFile("report.pdf", in: try makeFolder("Two", in: sources))

    // The engine and the paths are Sendable. The test class isn't, so it stays out of
    // the child tasks.
    let (engine, folder) = (CopyEngine(), destination)
    let (firstPath, secondPath) = (paths([first]), paths([second]))
    async let one = engine.copy(firstPath, into: folder)
    async let two = engine.copy(secondPath, into: folder)
    let reports = await [one, two]

    #expect(reports.allSatisfy { $0.copied.count == 1 })
    #expect(try entries(destination) == ["report 2.pdf", "report.pdf"])
  }

  // MARK: Folders and the destination

  @Test("A folder can't go into its own subfolder, and the rest of the batch still copies")
  func folderIntoItsOwnSubfolderFailsAndTheRestCopy() async throws {
    let folder = try makeFolder("Folder", in: sources)
    let inside = try makeFolder("Sub", in: folder)
    let other = try makeFile("other.txt", in: sources)

    let report = await copy([folder, other], into: inside)

    #expect(report.failed == [FailedItem(source: paths([folder])[0], reason: .intoItself)])
    #expect(report.copied.map(\.copy.lastPathComponent) == ["other.txt"])
    #expect(try entries(inside) == ["other.txt"])
  }

  @Test("A folder can't be copied into itself")
  func folderIntoItselfFails() async throws {
    let report = await copy([destination])

    #expect(report.failed.map(\.reason) == [.intoItself])
    #expect(try entries(destination).isEmpty)
  }

  @Test("A missing destination fails the whole batch")
  func missingDestinationFailsTheBatch() async throws {
    let file = try makeFile("report.pdf", in: sources)
    try FileManager.default.removeItem(at: destination)

    let report = await copy([file, file])

    #expect(report.problem == .missing)
    #expect(report.itemCount == 2)
    #expect(report.copied.isEmpty)
    #expect(report.failed.isEmpty)
  }

  @Test("A destination that disappears partway, like an unplugged drive, fails the rest")
  func destinationThatDisappearsFailsTheRest() async throws {
    let items = try ["a.txt", "b.txt", "c.txt"].map { try makeFile($0, in: sources) }
    let folder = destination
    // The download check runs just before each item copies, so it can pull the
    // destination away between the first item and the second.
    let engine = CopyEngine(isDownloaded: { url in
      if url.lastPathComponent == "b.txt" {
        try? FileManager.default.removeItem(at: folder)
      }
      return true
    })

    let report = await copy(items, engine: engine)

    #expect(report.problem == nil)
    #expect(report.copied.map(\.source) == paths([items[0]]))
    #expect(
      report.failed
        == paths(Array(items[1...])).map {
          FailedItem(source: $0, reason: .destinationGone)
        })
  }

  @Test("A destination that's a file, not a folder, fails the whole batch")
  func destinationThatIsAFileFailsTheBatch() async throws {
    let file = try makeFile("report.pdf", in: sources)
    let notAFolder = try makeFile("Inbox", in: root)

    let report = await copy([file], into: notAFolder)

    #expect(report.problem == .missing)
  }

  // MARK: Items that fail

  @Test("Missing and relative sources are reported as missing")
  func missingAndRelativeSourcesAreReported() async throws {
    let gone = sources.appending(path: "gone.txt").path(percentEncoded: false)

    let report = await CopyEngine().copy([gone, "relative.txt"], into: destination)

    #expect(
      report.failed == [
        FailedItem(source: gone, reason: .missing),
        FailedItem(source: "relative.txt", reason: .missing),
      ])
  }

  @Test("An item that isn't downloaded is skipped, and the rest copy")
  func itemThatIsNotDownloadedIsSkipped() async throws {
    let placeholder = try makeFile("cloud.txt", in: sources)
    let local = try makeFile("local.txt", in: sources)
    let engine = CopyEngine(isDownloaded: { $0.lastPathComponent != "cloud.txt" })

    let report = await copy([placeholder, local], engine: engine)

    #expect(report.failed.map(\.reason) == [.notDownloaded])
    #expect(try entries(destination) == ["local.txt"])
  }

  // MARK: Links and packages

  @Test("Symbolic links are copied as links, including a broken one and one inside a folder")
  func symbolicLinksCopyAsLinks() async throws {
    let manager = FileManager.default
    let target = try makeFile("target.txt", in: sources)
    let folder = try makeFolder("Folder", in: sources)
    let fileLink = sources.appending(path: "file link")
    let folderLink = sources.appending(path: "folder link")
    let broken = sources.appending(path: "broken link")
    try manager.createSymbolicLink(atPath: fileLink.path, withDestinationPath: target.path)
    try manager.createSymbolicLink(atPath: folderLink.path, withDestinationPath: folder.path)
    try manager.createSymbolicLink(atPath: broken.path, withDestinationPath: "/nowhere/at/all")
    try manager.createSymbolicLink(
      atPath: folder.appending(path: "inner link").path, withDestinationPath: "../target.txt")

    let report = await copy([fileLink, folderLink, broken, folder])

    #expect(report.failed.isEmpty)
    let copied = destination.path(percentEncoded: false)
    #expect(try manager.destinationOfSymbolicLink(atPath: copied + "file link") == target.path)
    #expect(try manager.destinationOfSymbolicLink(atPath: copied + "folder link") == folder.path)
    #expect(
      try manager.destinationOfSymbolicLink(atPath: copied + "broken link") == "/nowhere/at/all")
    #expect(
      try manager.destinationOfSymbolicLink(atPath: copied + "Folder/inner link") == "../target.txt"
    )
  }

  @Test("An app bundle and an RTFD package are copied whole")
  func packagesCopyWhole() async throws {
    let app = try makeFolder("Sample.app", in: sources)
    try makeFile("Info.plist", in: try makeFolder("Contents", in: app))
    try makeFile("Sample", in: try makeFolder("Contents/MacOS", in: app), contents: "binary")
    let rtfd = try makeFolder("Notes.rtfd", in: sources)
    try makeFile("TXT.rtf", in: rtfd, contents: "{\\rtf1}")

    let report = await copy([app, rtfd])

    #expect(report.failed.isEmpty)
    #expect(
      try contents(destination.appending(path: "Sample.app/Contents/MacOS/Sample")) == "binary")
    #expect(try contents(destination.appending(path: "Notes.rtfd/TXT.rtf")) == "{\\rtf1}")
  }

  // MARK: Volume and names

  @Test("A batch of 1,000 items copies every one, in order", .tags(.integration))
  func thousandItemsAllCopy() async throws {
    let files = try (1...1000).map {
      try makeFile(String(format: "item %04d.txt", $0), in: sources)
    }

    let report = await copy(files)

    #expect(report.failed.isEmpty)
    #expect(report.copied.map(\.source) == paths(files))
    #expect(try entries(destination).count == 1000)
  }

  @Test("Names with emoji and accents are copied unchanged")
  func emojiAndAccentedNamesCopy() async throws {
    let names = ["🎉 party.txt", "naïve résumé.pdf", "Ünïcödé 日本語.txt"]
    let files = try names.map { try makeFile($0, in: sources) }

    let report = await copy(files)

    #expect(report.failed.isEmpty)
    let copied = report.copied.map {
      $0.copy.lastPathComponent.precomposedStringWithCanonicalMapping
    }
    #expect(copied == names.map(\.precomposedStringWithCanonicalMapping))
  }

  @Test("On APFS, a composed name and a decomposed one collide")
  func accentedNamesCollideAcrossNormalizationForms() async throws {
    // open() keeps the composed form. FileManager, used for the source, decomposes it.
    let composed = "caf\u{E9}.txt"
    let descriptor = open(
      destination.path(percentEncoded: false) + composed, O_CREAT | O_WRONLY, 0o644)
    #expect(descriptor >= 0)
    close(descriptor)
    let file = try makeFile(composed, in: sources)

    let report = await copy([file])

    let names = try entries(destination).map(\.precomposedStringWithCanonicalMapping)
    #expect(names.sorted() == ["caf\u{E9} 2.txt", "caf\u{E9}.txt"])
    #expect(report.copied.count == 1)
  }

  @Test("A 255-byte name that collides gets a trimmed name that fits")
  func longNameCollisionFits() async throws {
    let long = String(repeating: "L", count: 251) + ".txt"
    try makeFile(long, in: destination)
    let file = try makeFile(long, in: sources)

    let report = await copy([file])

    let expected = String(repeating: "L", count: 249) + " 2.txt"
    #expect(report.copied.map(\.copy.lastPathComponent) == [expected])
    #expect(try entries(destination).contains(expected))
  }

  // MARK: Error mapping

  @Test(
    "The privacy hint covers the folders macOS protects",
    arguments: [
      ("/Users/me/Desktop/report.pdf", true),
      ("/Users/me/Documents", true),
      ("/Users/me/Downloads/a/b.zip", true),
      ("/Users/me/Library/Mobile Documents/com~apple~CloudDocs/x", true),
      ("/Volumes/Backup/x", true),
      ("/Users/me/Projects/x", false),
      ("/Users/me/DesktopNotes/x", false),
    ])
  func privacyHintCoversProtectedFolders(path: String, isProtected: Bool) {
    #expect(CopyEngine.isProtectedFolder(path, home: "/Users/me") == isProtected)
  }

  @Test("Each error maps to the failure the notification explains")
  func errorsMapToFailures() {
    let home = "/Users/me"
    #expect(CopyFailure(errno: ENOENT, path: "/x", home: home) == .missing)
    #expect(CopyFailure(errno: EACCES, path: "/x", home: home) == .noPermission)
    #expect(
      CopyFailure(errno: EPERM, path: "/Users/me/Desktop/x", home: home)
        == .notPermitted(protectedFolder: true))
    #expect(
      CopyFailure(errno: EPERM, path: "/x", home: home) == .notPermitted(protectedFolder: false))
    #expect(CopyFailure(errno: ENOSPC, path: "/x", home: home) == .outOfSpace)
    #expect(CopyFailure(errno: EDQUOT, path: "/x", home: home) == .outOfSpace)
    #expect(CopyFailure(errno: ENAMETOOLONG, path: "/x", home: home) == .nameTooLong)
    #expect(CopyFailure(errno: EIO, path: "/x", home: home) == .other(EIO))
  }
}

extension Tag {
  /// Slower tests that touch many files.
  @Tag static var integration: Self
}
