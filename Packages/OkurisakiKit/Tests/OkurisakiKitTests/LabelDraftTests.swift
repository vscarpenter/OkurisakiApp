import Testing

@testable import OkurisakiKit

struct LabelDraftTests {
  @Test("A blank draft stores the name from before the edit")
  func blankDraftStoresOriginalName() {
    let draft = LabelDraft(original: "Inbox")

    #expect(draft.label(for: "") == "Inbox")
    #expect(draft.label(for: "  ") == "Inbox")
    #expect(draft.label(for: "To Read") == "To Read")
  }

  // Settings saves a rename as it's typed, so each Backspace saves a shorter name.
  @Test("Clearing a name a letter at a time keeps the old name")
  func clearingLetterByLetterKeepsOldName() throws {
    var store = DestinationStore()
    let id = store.add(folderAt: "/Users/me/Inbox")
    let draft = LabelDraft(original: "Inbox")

    for typed in ["Inbo", "Inb", "In", "I", ""] {
      store.rename(id, to: draft.label(for: typed))
    }

    #expect(store.destination(withID: id)?.label == "Inbox")
  }
}
