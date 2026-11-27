import Foundation
import Testing

@testable import CopyEngine

struct CopyNamerTests {
  private func names(_ original: String, isFolder: Bool = false, count: Int = 3) -> [String] {
    let namer = CopyNamer(original: original, isFolder: isFolder)
    return (0..<count).map(namer.name(attempt:))
  }

  @Test("The first name is the original")
  func firstNameIsTheOriginal() {
    #expect(CopyNamer(original: "report.pdf", isFolder: false).name(attempt: 0) == "report.pdf")
  }

  @Test("Later names add a number before the extension")
  func nextNameAddsANumberBeforeTheExtension() {
    #expect(names("report.pdf") == ["report.pdf", "report 2.pdf", "report 3.pdf"])
    #expect(names("README") == ["README", "README 2", "README 3"])
    #expect(names("Sample.app") == ["Sample.app", "Sample 2.app", "Sample 3.app"])
  }

  @Test("Only the last extension splits off")
  func onlyTheLastExtensionSplits() {
    #expect(names("archive.tar.gz", count: 2) == ["archive.tar.gz", "archive.tar 2.gz"])
    #expect(names("big.file.name.txt", count: 2) == ["big.file.name.txt", "big.file.name 2.txt"])
  }

  @Test("A name that starts with a dot keeps it as part of the base")
  func dotFileHasNoExtension() {
    #expect(names(".env", count: 2) == [".env", ".env 2"])
  }

  @Test("A long name is trimmed so the numbered name fits in 255 bytes")
  func longNameTrimsToFit255Bytes() {
    let original = String(repeating: "L", count: 251) + ".txt"

    let next = CopyNamer(original: original, isFolder: false).name(attempt: 1)

    #expect(next.utf8.count == 255)
    #expect(next.hasSuffix(" 2.txt"))
    #expect(next.hasPrefix(String(repeating: "L", count: 249)))
  }

  @Test("Trimming never splits a character, and it counts bytes in decomposed form")
  func trimKeepsWholeCharacters() {
    // "é" is 2 bytes composed and 3 decomposed, and "🎉" is 4 bytes. The name is 255
    // bytes decomposed, so the numbered name has to drop whole characters to fit.
    let original = String(repeating: "é", count: 61) + String(repeating: "🎉", count: 17) + ".txt"
    #expect(original.decomposedStringWithCanonicalMapping.utf8.count == 255)

    let next = CopyNamer(original: original, isFolder: false).name(attempt: 1)

    #expect(next.decomposedStringWithCanonicalMapping.utf8.count <= 255)
    #expect(next.hasSuffix(" 2.txt"))
    #expect(next.unicodeScalars.allSatisfy { $0.properties.isEmoji || $0.isASCII || $0 == "é" })
    #expect(next.hasPrefix(String(repeating: "é", count: 61)))
  }

  @Test("Trimming doesn't leave a space before the number")
  func trimDropsTrailingSpaces() {
    let original = String(repeating: "a", count: 248) + " b.txt"

    let next = CopyNamer(original: original, isFolder: false).name(attempt: 1)

    #expect(next == String(repeating: "a", count: 248) + " 2.txt")
  }
}
