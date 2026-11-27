import Foundation
import Testing

@testable import CopyEngine

/// Copies onto file systems a USB drive might use. Some of them can't rename
/// exclusively, so these check that a copy still never replaces anything there. Each
/// test makes a small disk image, so the suite runs only when asked:
///
///     OKURISAKI_VOLUMES=1 swift test --package-path Packages/OkurisakiKit --filter OtherVolumeTests
@Suite(.enabled(if: ProcessInfo.processInfo.environment["OKURISAKI_VOLUMES"] == "1"))
final class OtherVolumeTests {
  static let fileSystems = ["ExFAT", "MS-DOS FAT32", "HFS+"]
  private let root: URL
  private var image: DiskImage?

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "OtherVolumeTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  deinit {
    image?.detach()
    try? FileManager.default.removeItem(at: root)
  }

  @Test("A name collision keeps both", arguments: fileSystems)
  func collisionKeepsBoth(fileSystem: String) async throws {
    let volume = try attachVolume(fileSystem)
    let sources = root.appending(path: "Sources", directoryHint: .isDirectory)
    try write("new", to: sources.appending(path: "report.pdf"))
    try write("inside", to: sources.appending(path: "Photos/a.txt"))
    try write("old", to: volume.appending(path: "report.pdf"))
    try write("old", to: volume.appending(path: "Photos/a.txt"))

    let report = await CopyEngine().copy(
      [sources.appending(path: "report.pdf"), sources.appending(path: "Photos")].map {
        $0.path(percentEncoded: false)
      }, into: volume)

    #expect(report.problem == nil)
    #expect(report.failed.isEmpty, "\(report.failed)")
    #expect(try read(volume.appending(path: "report.pdf")) == "old")
    #expect(try read(volume.appending(path: "report 2.pdf")) == "new")
    #expect(try read(volume.appending(path: "Photos/a.txt")) == "old")
    #expect(try read(volume.appending(path: "Photos 2/a.txt")) == "inside")
    let leftovers = try FileManager.default.contentsOfDirectory(
      atPath: volume.path(percentEncoded: false)
    ).filter { $0.hasPrefix(".okurisaki") }
    #expect(leftovers.isEmpty)
  }

  @Test("The exclusive rename never replaces what's already there", arguments: fileSystems)
  func exclusiveRenameNeverReplaces(fileSystem: String) throws {
    let folder = try attachVolume(fileSystem).path(percentEncoded: false)
    try write("probe", to: URL(filePath: folder + "/probe"))
    let supported = renamex_np(folder + "/probe", folder + "/probed", UInt32(RENAME_EXCL)) == 0
    print("Volumes: \(fileSystem) renames exclusively: \(supported ? "yes" : "no, errno \(errno)")")
    try write("mine", to: URL(filePath: folder + "/mine"))
    try write("theirs", to: URL(filePath: folder + "/theirs"))
    try FileManager.default.createDirectory(
      atPath: folder + "/my folder/inside", withIntermediateDirectories: true)
    try FileManager.default.createDirectory(
      atPath: folder + "/empty folder", withIntermediateDirectories: true)

    let ontoFile = CopyEngine.renameExclusively(folder + "/mine", to: folder + "/theirs")
    let fileError = errno
    // A plain rename would replace an empty folder.
    let ontoFolder = CopyEngine.renameExclusively(
      folder + "/my folder", to: folder + "/empty folder")
    let folderError = errno
    let ontoFreeName = CopyEngine.renameExclusively(folder + "/mine", to: folder + "/free")

    #expect(ontoFile == -1)
    #expect(fileError == EEXIST)
    #expect(try read(URL(filePath: folder + "/theirs")) == "theirs")
    #expect(ontoFolder == -1)
    #expect(folderError == EEXIST)
    #expect(FileManager.default.fileExists(atPath: folder + "/my folder/inside"))
    #expect(ontoFreeName == 0)
    #expect(try read(URL(filePath: folder + "/free")) == "mine")
  }

  @Test("Two batches at once never replace each other's copies", arguments: fileSystems)
  func twoBatchesNeverReplaceEachOther(fileSystem: String) async throws {
    let volume = try attachVolume(fileSystem)
    let count = 200
    let first = try makeBatch(named: "First", count: count)
    let second = try makeBatch(named: "Second", count: count)
    let engine = CopyEngine()

    async let one = engine.copy(first, into: volume)
    async let two = engine.copy(second, into: volume)
    let reports = await [one, two]

    #expect(reports.allSatisfy { $0.failed.isEmpty && $0.problem == nil })
    let copies = try FileManager.default.contentsOfDirectory(
      atPath: volume.path(percentEncoded: false)
    ).filter { $0.hasPrefix("item") }
    let texts = try copies.map { try read(volume.appending(path: $0)) }
    #expect(copies.count == 2 * count)
    #expect(texts.filter { $0 == "First" }.count == count)
    #expect(texts.filter { $0 == "Second" }.count == count)
  }

  /// `count` files named "item 1.txt" and up, each holding the batch's name.
  private func makeBatch(named name: String, count: Int) throws -> [String] {
    let folder = root.appending(path: name, directoryHint: .isDirectory)
    return try (1...count).map { number in
      let file = folder.appending(path: "item \(number).txt")
      try write(name, to: file)
      return file.path(percentEncoded: false)
    }
  }

  private func attachVolume(_ fileSystem: String) throws -> URL {
    let image = try DiskImage(fileSystem: fileSystem, size: "64m", in: root)
    self.image = image
    return image.mountPoint
  }

  private func write(_ text: String, to file: URL) throws {
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: file)
  }

  private func read(_ file: URL) throws -> String {
    String(decoding: try Data(contentsOf: file), as: UTF8.self)
  }
}
