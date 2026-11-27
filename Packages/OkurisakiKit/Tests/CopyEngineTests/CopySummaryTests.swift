import Foundation
import Testing

@testable import CopyEngine

struct CopySummaryTests {
  private let inbox = URL(filePath: "/Users/me/Inbox", directoryHint: .isDirectory)

  private func copied(_ name: String) -> CopiedItem {
    CopiedItem(source: "/Users/me/Desktop/\(name)", copy: inbox.appending(path: name))
  }

  private func failed(_ name: String, _ reason: CopyFailure) -> FailedItem {
    FailedItem(source: "/Users/me/Desktop/\(name)", reason: reason)
  }

  private func summary(
    copied: [CopiedItem] = [], failed: [FailedItem] = [], problem: DestinationProblem? = nil,
    itemCount: Int? = nil
  ) -> CopySummary {
    let report = CopyReport(
      destination: inbox, problem: problem, itemCount: itemCount ?? copied.count + failed.count,
      copied: copied, failed: failed)
    return CopySummary(report, destinationLabel: "Inbox")
  }

  @Test("A batch that copied everything says how many, with no body")
  func allCopiedTitles() {
    #expect(
      summary(copied: [copied("a.txt")]) == CopySummary(title: "Copied 1 item to Inbox", body: ""))
    #expect(
      summary(copied: [copied("a.txt"), copied("b.txt"), copied("c.txt")]).title
        == "Copied 3 items to Inbox")
  }

  @Test("A partial batch shows both counts and explains the first failure")
  func partialBatchShowsBothCounts() {
    let one = summary(
      copied: [copied("a.txt"), copied("b.txt")], failed: [failed("c.txt", .missing)])
    #expect(one.title == "Copied 2 of 3 items to Inbox")
    #expect(one.body == "“c.txt” was moved or deleted before it could be copied.")

    let three = summary(
      copied: [copied("a.txt")],
      failed: [failed("b.txt", .notDownloaded), failed("c.txt", .missing), failed("d", .missing)])
    #expect(three.title == "Copied 1 of 4 items to Inbox")
    #expect(
      three.body
        == "“b.txt” isn't downloaded. Download it in Finder, then send it again. "
        + "2 more items couldn't be copied either.")

    let two = summary(
      copied: [copied("a.txt")], failed: [failed("b", .missing), failed("c", .missing)])
    #expect(two.body.hasSuffix(" 1 more item couldn't be copied either."))
  }

  @Test("A batch that copied nothing says so")
  func nothingCopied() {
    #expect(
      summary(failed: [failed("a.txt", .intoItself)]).title == "Couldn't copy 1 item to Inbox")
    #expect(
      summary(failed: [failed("a", .missing), failed("b", .missing)]).title
        == "Couldn't copy 2 items to Inbox")
  }

  @Test(
    "A destination problem gets one title and a body that names the cause",
    arguments: [
      (
        DestinationProblem.missing,
        "Okurisaki can't find Inbox. If it's on a drive, connect the drive and send the items again."
      ),
      (.noPermission, "You don't have permission to add items to Inbox."),
      (
        .notPermitted(protectedFolder: true),
        "macOS didn't let Okurisaki add items to Inbox. Allow it in System Settings › "
          + "Privacy & Security › Files & Folders."
      ),
      (
        .notPermitted(protectedFolder: false),
        "macOS didn't let Okurisaki add items to Inbox. If the folder is locked, unlock it in "
          + "its Get Info window."
      ),
      (.readOnly, "Inbox is on a read-only volume."),
      (.other(EIO), "Okurisaki couldn't use Inbox (error 5)."),
    ])
  func destinationProblems(problem: DestinationProblem, body: String) {
    let result = summary(problem: problem, itemCount: 3)
    #expect(result.title == "Couldn't copy 3 items to Inbox")
    #expect(result.body == body)
  }

  @Test(
    "Each failure has a message that says what to do",
    arguments: [
      (CopyFailure.missing, "“a.txt” was moved or deleted before it could be copied."),
      (
        .destinationGone,
        "Inbox disappeared before “a.txt” could be copied. If it's on a drive, connect it and "
          + "send the rest again."
      ),
      (.intoItself, "“a.txt” can't be copied into a folder inside itself."),
      (.notDownloaded, "“a.txt” isn't downloaded. Download it in Finder, then send it again."),
      (.noPermission, "You don't have permission to read “a.txt”."),
      (
        .notPermitted(protectedFolder: true),
        "macOS didn't let Okurisaki read “a.txt”. Allow it in System Settings › "
          + "Privacy & Security › Files & Folders."
      ),
      (.notPermitted(protectedFolder: false), "macOS didn't let Okurisaki read “a.txt”."),
      (.outOfSpace, "Inbox doesn't have enough space for “a.txt”."),
      (.nameTooLong, "“a.txt” has a name that's too long for Inbox."),
      (.other(EIO), "“a.txt” couldn't be copied (error 5)."),
    ])
  func failureMessages(reason: CopyFailure, message: String) {
    #expect(summary(failed: [failed("a.txt", reason)]).body == message)
  }

  @Test("A folder's name comes through without its trailing slash")
  func folderNameDropsTrailingSlash() {
    let folder = FailedItem(source: "/Users/me/Desktop/Photos/", reason: .intoItself)
    #expect(
      summary(failed: [folder]).body == "“Photos” can't be copied into a folder inside itself.")
  }
}
