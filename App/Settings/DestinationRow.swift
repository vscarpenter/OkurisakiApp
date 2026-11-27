import OkurisakiKit
import SwiftUI

/// One destination in the settings list: its name, editable in place, and its path.
///
/// The name field saves each change as it's typed, so a rename survives closing the
/// window or quitting without pressing Return. It edits a local draft, because the
/// store trims spaces and ignores a blank name. Bound to the store directly, the field
/// would drop a typed space or bounce a cleared name back. While the field is blank, it
/// saves the name from before the edit. Clearing a name a letter at a time can't leave
/// one letter behind. When editing ends, the field shows the name the store kept.
struct DestinationRow: View {
  @Binding var label: String
  let path: String
  let isMissing: Bool

  @State private var draft = ""
  /// The rename in progress, started when the field gains focus.
  @State private var rename: LabelDraft?
  @FocusState private var isEditing: Bool

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: isMissing ? "questionmark.folder" : "folder")
        .font(.title2)
        .foregroundStyle(isMissing ? Color.orange : Color.accentColor)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        TextField("Name", text: $draft)
          .textFieldStyle(.plain)
          .focused($isEditing)
          .onSubmit(finishRename)
        Text(path)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
      if isMissing {
        Text("Missing")
          .font(.caption.bold())
          .foregroundStyle(.orange)
          .help("Okurisaki can't find this folder, so it's off in the Send To menu.")
      }
    }
    .padding(.vertical, 2)
    .onAppear { draft = label }
    .onChange(of: draft) { label = rename?.label(for: draft) ?? draft }
    .onChange(of: label) {
      if !isEditing { draft = label }
    }
    .onChange(of: isEditing) {
      if isEditing {
        rename = LabelDraft(original: label)
      } else {
        rename = nil
        showSavedName()
      }
    }
  }

  private func showSavedName() {
    draft = label
  }

  /// Return keeps focus in the field, so the next rename starts from the saved name.
  private func finishRename() {
    rename = LabelDraft(original: label)
    showSavedName()
  }
}
