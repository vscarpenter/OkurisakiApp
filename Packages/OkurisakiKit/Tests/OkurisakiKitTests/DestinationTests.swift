import Testing

@testable import OkurisakiKit

struct DestinationTests {
  @Test(
    "Paths inside a Trash folder count as trashed",
    arguments: ["/Users/me/.Trash/Inbox", "/Volumes/Backup/.Trashes/501/Photos"])
  func pathInTrashIsTrashed(path: String) {
    #expect(Destination.isInTrash(path))
  }

  @Test(
    "Other paths don't, even with Trash in a name",
    arguments: ["/Users/me/Inbox", "/Users/me/Trash Talk", "/Users/me/.Trash-notes"])
  func otherPathsAreNotTrashed(path: String) {
    #expect(!Destination.isInTrash(path))
  }
}
