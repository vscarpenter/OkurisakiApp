import Foundation

/// A rename in progress in the settings window, which saves the name as it's typed.
///
/// Each Backspace saves a shorter name, so clearing "Inbox" a letter at a time would
/// otherwise leave "I" behind. While the draft is blank, the label to save is the name
/// from before the edit began.
///
/// ```swift
/// let draft = LabelDraft(original: "Inbox")
/// draft.label(for: "")         // "Inbox"
/// draft.label(for: "To Read")  // "To Read"
/// ```
public struct LabelDraft: Equatable, Sendable {
  public let original: String

  public init(original: String) {
    self.original = original
  }

  /// The label to save for what's in the field now.
  public func label(for typed: String) -> String {
    typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? original : typed
  }
}
