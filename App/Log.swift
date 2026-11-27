import Foundation
import os

enum Log {
  static let requests = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "okurisaki", category: "requests")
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
}
