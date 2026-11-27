import Foundation
import os

enum Log {
  static let finder = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki.finder", category: "extension")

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
