import Foundation

/// The notification text for one batch: a title with the counts and the destination,
/// and a body that explains the first failure and what to do about it.
///
/// ```swift
/// let summary = CopySummary(report, destinationLabel: "Inbox")
/// summary.title  // "Copied 2 of 3 items to Inbox"
/// ```
public struct CopySummary: Equatable, Sendable {
  public let title: String
  /// Empty when everything copied.
  public let body: String

  public init(title: String, body: String) {
    self.title = title
    self.body = body
  }

  public init(_ report: CopyReport, destinationLabel label: String) {
    if let problem = report.problem {
      self.init(
        title: "Couldn't copy \(Self.items(report.itemCount)) to \(label)",
        body: Self.message(for: problem, label: label))
      return
    }
    let title =
      if report.failed.isEmpty {
        "Copied \(Self.items(report.copied.count)) to \(label)"
      } else if report.copied.isEmpty {
        "Couldn't copy \(Self.items(report.failed.count)) to \(label)"
      } else {
        "Copied \(report.copied.count.formatted()) of \(Self.items(report.itemCount)) to \(label)"
      }
    self.init(title: title, body: Self.body(for: report.failed, label: label))
  }

  private static func body(for failed: [FailedItem], label: String) -> String {
    guard let first = failed.first else { return "" }
    let name = URL(filePath: first.source).lastPathComponent
    let message = message(for: first.reason, name: "“\(name)”", label: label)
    let others = failed.count - 1
    guard others > 0 else { return message }
    return message + " \(others.formatted()) more \(others == 1 ? "item" : "items") "
      + "couldn't be copied either."
  }

  private static func message(for problem: DestinationProblem, label: String) -> String {
    switch problem {
    case .missing:
      "Okurisaki can't find \(label). If it's on a drive, connect the drive and send the items again."
    case .noPermission:
      "You don't have permission to add items to \(label)."
    case .notPermitted(let protectedFolder):
      "macOS didn't let Okurisaki add items to \(label). "
        + (protectedFolder
          ? filesAndFoldersHint : "If the folder is locked, unlock it in its Get Info window.")
    case .readOnly:
      "\(label) is on a read-only volume."
    case .other(let code):
      "Okurisaki couldn't use \(label) (error \(code))."
    }
  }

  private static func message(for reason: CopyFailure, name: String, label: String) -> String {
    switch reason {
    case .missing: "\(name) was moved or deleted before it could be copied."
    case .destinationGone:
      "\(label) disappeared before \(name) could be copied. If it's on a drive, connect it "
        + "and send the rest again."
    case .intoItself: "\(name) can't be copied into a folder inside itself."
    case .notDownloaded: "\(name) isn't downloaded. Download it in Finder, then send it again."
    case .noPermission: "You don't have permission to read \(name)."
    case .notPermitted(let protectedFolder):
      "macOS didn't let Okurisaki read \(name)."
        + (protectedFolder ? " " + filesAndFoldersHint : "")
    case .outOfSpace: "\(label) doesn't have enough space for \(name)."
    case .nameTooLong: "\(name) has a name that's too long for \(label)."
    case .other(let code): "\(name) couldn't be copied (error \(code))."
    }
  }

  private static let filesAndFoldersHint =
    "Allow it in System Settings › Privacy & Security › Files & Folders."

  private static func items(_ count: Int) -> String {
    "\(count.formatted()) \(count == 1 ? "item" : "items")"
  }
}
