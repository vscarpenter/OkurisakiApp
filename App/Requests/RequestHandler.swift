import FinderSync
import Foundation
import OkurisakiKit

/// Turns an incoming `okurisaki://` URL into work.
///
/// Phase 1 logs what each request asks for. The destination store and the copy
/// engine take over in later phases.
struct RequestHandler {
  let inbox: RequestInbox

  func handle(_ url: URL) {
    guard let handoff = HandoffURL(url: url) else {
      Log.requests.personal("Ignored a URL that isn't an Okurisaki request", url.absoluteString)
      return
    }
    switch handoff {
    case .send(let requestID):
      receive(requestID)
    case .settings:
      // Phase 1 checks the system's extension pane here. Phase 2 opens the settings window.
      Log.requests.notice(
        "Settings requested. Extension enabled: \(FIFinderSyncController.isExtensionEnabled)")
      FIFinderSyncController.showExtensionManagementInterface()
    }
  }

  private func receive(_ requestID: UUID) {
    let request: SendRequest
    do {
      request = try inbox.take(id: requestID)
    } catch {
      Log.requests.personal(
        "Couldn't read request \(requestID.uuidString)", String(describing: error))
      return
    }
    Log.requests.notice(
      """
      Request \(request.id.uuidString, privacy: .public) for destination \
      \(request.destinationID.uuidString, privacy: .public) with \(request.sources.count) items
      """)
    for source in request.sources {
      Log.requests.personal("Source", source)
    }
  }
}
