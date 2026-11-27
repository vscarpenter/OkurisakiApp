import Foundation
import os

enum Log {
  static let finder = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki.finder", category: "extension")

  /// Records which copy of the extension is running. A result counts only from the copy
  /// in /Applications, because a build in DerivedData can run for a moment after Xcode
  /// registers it (see `docs/adr/0001-architecture.md`).
  static func provenance() {
    let installed = Bundle.main.bundlePath.hasPrefix("/Applications/")
    finder.notice("Running from /Applications: \(installed)")
  }

  /// Logs an error's domain and code publicly and its description privately, because
  /// descriptions often contain paths.
  static func failure(_ context: String, _ error: any Error) {
    let nsError = error as NSError
    finder.error(
      """
      \(context, privacy: .public): \(nsError.domain, privacy: .public) \(nsError.code) \
      \(String(describing: error), privacy: .private)
      """)
  }
}
