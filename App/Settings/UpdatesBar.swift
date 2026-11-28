import Combine
import Sparkle
import SwiftUI

/// The update controls under the destination list. Sparkle asks on the second launch
/// whether to check automatically, and offers to download and install updates on its
/// own. These switches change both answers later.
struct UpdatesBar: View {
  let updater: SPUUpdater

  @State private var checksAutomatically = false
  @State private var downloadsAutomatically = false
  @State private var canCheck = false

  var body: some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading) {
        Toggle(
          "Check for updates automatically",
          isOn: setting(\.automaticallyChecksForUpdates, shown: checksAutomatically))
        // Sparkle downloads on its own only as part of an automatic check.
        Toggle(
          "Automatically download and install updates",
          isOn: setting(\.automaticallyDownloadsUpdates, shown: downloadsAutomatically)
        )
        .disabled(!checksAutomatically)
      }
      Spacer()
      Button("Check for Updates…") { updater.checkForUpdates() }
        .disabled(!canCheck)
    }
    .padding(8)
    // Sparkle changes these values on its own, such as when the person answers its
    // second-launch question, so the settings window follows them.
    .onReceive(changes(of: \.automaticallyChecksForUpdates)) { checksAutomatically = $0 }
    .onReceive(changes(of: \.automaticallyDownloadsUpdates)) { downloadsAutomatically = $0 }
    .onReceive(changes(of: \.canCheckForUpdates)) { canCheck = $0 }
  }

  /// Writes to Sparkle only when the person flips the switch. Sparkle's setter also
  /// restarts its update schedule, so echoing its own value back isn't free.
  private func setting(_ key: ReferenceWritableKeyPath<SPUUpdater, Bool>, shown: Bool)
    -> Binding<Bool>
  {
    Binding(get: { shown }, set: { updater[keyPath: key] = $0 })
  }

  /// Sparkle reports a change made outside the app, such as with `defaults write`, on
  /// whatever thread noticed it, so this moves each value to the main thread.
  private func changes(of key: KeyPath<SPUUpdater, Bool>) -> AnyPublisher<Bool, Never> {
    updater.publisher(for: key).receive(on: DispatchQueue.main).eraseToAnyPublisher()
  }
}
