import Foundation
import Testing

@testable import CopyEngine

/// Times a 5 GB copy twice: once on the same volume, where APFS should clone it, and
/// once into a temporary disk image, which macOS treats as another volume. It answers
/// the plan's progress-window question, so it runs only when asked:
///
///     OKURISAKI_TIMING=1 swift test --package-path Packages/OkurisakiKit --filter TimingTests
///
/// It makes its own temporary folder and disk image and removes both, so no real drive
/// is touched.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["OKURISAKI_TIMING"] == "1"))
final class TimingTests {
  private static let fileSize = 5 * 1024 * 1024 * 1024
  private let root: URL
  private var image: DiskImage?

  init() throws {
    root = FileManager.default.temporaryDirectory
      .appending(path: "TimingTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  deinit {
    image?.detach()
    try? FileManager.default.removeItem(at: root)
  }

  @Test("A 5 GB file clones on the same volume and copies into a disk image")
  func copiesFiveGigabytes() async throws {
    let source = try makeLargeFile()
    let sameVolume = root.appending(path: "Same volume", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: sameVolume, withIntermediateDirectories: true)
    let image = try DiskImage(fileSystem: "APFS", size: "6g", in: root)
    self.image = image
    let otherVolume = image.mountPoint

    let clone = try await timedCopy(source, into: sameVolume)
    let copy = try await timedCopy(source, into: otherVolume)

    // The numbers are the point of this test, so it prints them for the ADR.
    print("Timing: same-volume copy of 5 GiB took \(clone) seconds")
    print("Timing: copy of 5 GiB into a disk image took \(copy) seconds")
  }

  private func timedCopy(_ source: URL, into folder: URL) async throws -> String {
    let clock = ContinuousClock()
    var report: CopyReport?
    let elapsed = await clock.measure {
      report = await CopyEngine().copy([source.path(percentEncoded: false)], into: folder)
    }
    let copied = try #require(report?.copied.first?.copy)
    let size = try FileManager.default.attributesOfItem(atPath: copied.path(percentEncoded: false))[
      .size]
    #expect(size as? Int == Self.fileSize)
    let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    return seconds.formatted(.number.precision(.fractionLength(2)))
  }

  /// Real bytes, not a sparse file, so the copy has to move all of them.
  private func makeLargeFile() throws -> URL {
    let file = root.appending(path: "large.bin")
    FileManager.default.createFile(atPath: file.path(percentEncoded: false), contents: nil)
    let handle = try FileHandle(forWritingTo: file)
    defer { try? handle.close() }
    let chunkSize = 64 * 1024 * 1024
    let chunk = Data((0..<chunkSize).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
    for _ in 0..<(Self.fileSize / chunkSize) {
      try handle.write(contentsOf: chunk)
    }
    return file
  }
}
