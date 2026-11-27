import CopyEngine
import Foundation
import OkurisakiKit

/// Turns an incoming `okurisaki://` URL into work.
///
/// A send request is validated against the destination store, then its items are
/// copied off the main actor, and one notification reports the result.
struct RequestHandler {
  private static let validator = RequestValidator()

  let inbox: RequestInbox
  let destinations: DestinationsModel
  let windows: WindowCoordinator
  let engine: CopyEngine
  let notifier: ResultNotifier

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

  /// Removes request files that should never run. Called once at launch.
  func sweepInbox() {
    do {
      let removed = try inbox.sweep(now: .now)
      if removed > 0 {
        Log.requests.notice("Removed \(removed) stale or invalid request files")
      }
    } catch {
      Log.requests.failure("Couldn't sweep the request inbox", error)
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
      // The refresh may have found the folder somewhere new.
      let destination =
        destinations.store.destination(withID: validated.destination.id) ?? validated.destination
      Log.requests.notice(
        """
        Request \(validated.id.uuidString, privacy: .public) is valid: \
        \(validated.sources.count) items found, \(validated.missingSources.count) missing
        """)
      // The engine reports missing items itself, so it gets the whole list in order.
      copy(request.sources, to: destination)
    } catch {
      Log.requests.error(
        """
        Rejected request \(request.id.uuidString, privacy: .public): \
        \(String(describing: error), privacy: .public)
        """)
    }
  }

  private func copy(_ sources: [String], to destination: Destination) {
    let folder = URL(filePath: destination.path, directoryHint: .isDirectory)
    let label = destination.label
    let (engine, notifier) = (engine, notifier)
    Task {
      let report = await engine.copy(sources, into: folder)
      Self.log(report, label: label)
      notifier.post(report, label: label)
    }
  }

  private static func log(_ report: CopyReport, label: String) {
    if let problem = report.problem {
      Log.requests.error(
        """
        Couldn't copy \(report.itemCount) items: \
        \(String(describing: problem), privacy: .public)
        """)
    } else {
      Log.requests.notice("Copied \(report.copied.count) of \(report.itemCount) items")
    }
    Log.requests.personal(
      "Destination", "\(label) at \(report.destination.path(percentEncoded: false))")
    // The reasons hold no paths, so they're public. The names stay personal.
    for item in report.failed {
      Log.requests.personal("Couldn't copy (\(item.reason))", item.source)
    }
  }
}
