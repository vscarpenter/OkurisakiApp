import Foundation

/// Names a copy the way Finder's "Keep Both" does: "report.pdf", then "report 2.pdf",
/// then "report 3.pdf".
///
/// The engine tries each name in turn with an exclusive rename, so a name that's taken
/// moves on to the next one without any gap between checking and using it.
///
/// ```swift
/// let namer = CopyNamer(original: "report.pdf", isFolder: false)
/// namer.name(attempt: 0)  // "report.pdf"
/// namer.name(attempt: 1)  // "report 2.pdf"
/// ```
public struct CopyNamer: Sendable {
  /// The longest name APFS and HFS+ accept, in bytes.
  public static let maxNameBytes = 255

  public let original: String
  private let base: String
  /// Includes the leading dot, or is empty.
  private let suffix: String

  /// - Parameter isFolder: True for a plain folder. A package, such as an app, counts
  ///   as a file, because its extension says what it is.
  public init(original: String, isFolder: Bool) {
    self.original = original
    let ext = (original as NSString).pathExtension
    let stem = (original as NSString).deletingPathExtension
    if isFolder || ext.isEmpty || stem.isEmpty {
      (base, suffix) = (original, "")
    } else {
      (base, suffix) = (stem, "." + ext)
    }
  }

  /// The name for one attempt. Attempt 0 is the original, and attempt 1 adds " 2".
  public func name(attempt: Int) -> String {
    guard attempt > 0 else { return original }
    let number = " \(attempt + 1)"
    var trimmed = base
    while !trimmed.isEmpty, Self.byteCount(trimmed + number + suffix) > Self.maxNameBytes {
      trimmed.removeLast()
    }
    // A trim can stop just after a space, which would leave two before the number.
    while trimmed.last == " " {
      trimmed.removeLast()
    }
    return trimmed + number + suffix
  }

  /// Foundation hands names to the file system in decomposed form, so that's the form
  /// whose length has to fit.
  static func byteCount(_ name: String) -> Int {
    name.decomposedStringWithCanonicalMapping.utf8.count
  }
}
