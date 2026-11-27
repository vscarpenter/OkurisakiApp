import Foundation
import os

enum Log {
  static let requests = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki", category: "requests")
  static let settings = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki", category: "settings")
  static let updates = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki", category: "updates")
}

extension Logger {
  /// Logs a value that can identify the user, such as a file path.
  ///
  /// Debug builds show the value so manual tests can read it with `log show`.
  /// Release builds redact it. Log privacy has to be a compile-time constant, which is
  /// why this takes two calls instead of one call with a variable.
  func personal(_ label: String, _ value: String) {
    #if DEBUG
      notice("\(label, privacy: .public): \(value, privacy: .public)")
    #else
      notice("\(label, privacy: .public): \(value, privacy: .private)")
    #endif
  }

  /// Logs an error's domain and code publicly and its description privately, because
  /// descriptions often hold paths, such as the App Group container's.
  func failure(_ context: String, _ error: any Error) {
    let nsError = error as NSError
    self.error(
      """
      \(context, privacy: .public): \(nsError.domain, privacy: .public) \(nsError.code) \
      \(String(describing: error), privacy: .private)
      """)
  }
}
