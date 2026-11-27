import Foundation
import OkurisakiKit

/// Turns an incoming `okurisaki://` URL into work.
///
/// Phase 2 validates each request against the destination store and logs the result.
/// The copy engine takes over in Phase 3.
struct RequestHandler {
  private static let validator = RequestValidator()

  let inbox: RequestInbox
  let destinations: DestinationsModel
  let windows: WindowCoordinator

  func handle(_ url: URL) {
    guard let handoff = HandoffURL(url: url) else {
      Log.requests.personal("Ignored a URL that isn't an Okurisaki request", url.absoluteString)
      return
    }
    switch handoff {
    case .send(let requestID):
      receive(requestID)
    case .settings:
      windows.showSettings()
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
    do {
      let validated = try Self.validator.validate(
        request, against: destinations.store, now: .now)
      // The plan resolves bookmarks before acting on a request, so the path is current.
      // Only a request that passed gets this far, so a stale or forged one can't make
      // the host rewrite the destinations file.
      destinations.refreshLocations()
      log(validated)
    } catch {
      Log.requests.error(
        """
        Rejected request \(request.id.uuidString, privacy: .public): \
        \(String(describing: error), privacy: .public)
        """)
    }
  }

  private func log(_ validated: ValidatedRequest) {
    // The refresh may have found the folder somewhere new.
    let destination =
      destinations.store.destination(withID: validated.destination.id) ?? validated.destination
    let isMissing = destinations.missingIDs.contains(destination.id)
    Log.requests.notice(
      """
      Request \(validated.id.uuidString, privacy: .public) is valid: \
      \(validated.sources.count) items found, \(validated.missingSources.count) missing, \
      destination folder missing: \(isMissing)
      """)
    Log.requests.personal("Destination", "\(destination.label) at \(destination.path)")
    for source in validated.sources {
      Log.requests.personal("Source", source)
    }
    for source in validated.missingSources {
      Log.requests.personal("Missing source", source)
    }
  }
}
