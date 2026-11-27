import Foundation

/// Checks a request against the destination store before the host acts on it.
///
/// `HandoffURL` and `RequestInbox` already guarantee a well-formed ID and a real
/// request file. This covers the rest of the plan's rules: the request is recent, its
/// destination exists, and it names at least one item. Items that no longer exist
/// don't stop the request. They come back as `missingSources`, so the report can list
/// them as failures.
///
/// ```swift
/// let validated = try RequestValidator().validate(request, against: store, now: .now)
/// ```
public struct RequestValidator: Sendable {
  /// Requests older than 10 minutes never run, so a stale click can't surprise anyone.
  public static let defaultMaxAge: TimeInterval = 10 * 60
  /// How far a request's date may run ahead of the host's clock.
  public static let allowedClockSkew: TimeInterval = 60

  public let maxAge: TimeInterval
  private let fileExists: @Sendable (String) -> Bool

  public init(
    maxAge: TimeInterval = defaultMaxAge,
    fileExists: @escaping @Sendable (String) -> Bool = { path in
      // lstat, not fileExists(atPath:), which follows links. A symbolic link is an
      // item in its own right, and the engine copies it as a link, even a broken one.
      var info = stat()
      return lstat(path, &info) == 0
    }
  ) {
    self.maxAge = maxAge
    self.fileExists = fileExists
  }

  public func validate(_ request: SendRequest, against store: DestinationStore, now: Date)
    throws(RequestValidationError) -> ValidatedRequest
  {
    let age = now.timeIntervalSince(request.createdAt)
    guard age <= maxAge else { throw .expired }
    // Without this check, a request dated years ahead would never expire.
    guard age >= -Self.allowedClockSkew else { throw .datedInTheFuture }
    guard let destination = store.destination(withID: request.destinationID) else {
      throw .unknownDestination(request.destinationID)
    }
    guard !request.sources.isEmpty else { throw .noSources }

    // The extension writes absolute paths. A relative one would resolve against the
    // host's working folder, so it counts as missing without a look at the disk.
    let (found, missing) = request.sources.reduce(into: ([String](), [String]())) {
      lists, source in
      if source.hasPrefix("/"), fileExists(source) {
        lists.0.append(source)
      } else {
        lists.1.append(source)
      }
    }
    return ValidatedRequest(
      id: request.id, destination: destination, sources: found, missingSources: missing)
  }
}

/// A request that passed validation, with its destination looked up.
public struct ValidatedRequest: Equatable, Sendable {
  public let id: UUID
  public let destination: Destination
  /// Sources that exist, in Finder's order.
  public let sources: [String]
  /// Sources that no longer exist. Each one counts as a failure in the report.
  public let missingSources: [String]
}

/// Why a request was rejected.
public enum RequestValidationError: Error, Equatable {
  /// The request is older than the validator's maximum age.
  case expired
  /// The request is dated further ahead than clock skew explains.
  case datedInTheFuture
  /// The destination isn't in the store, for example because it was just removed.
  case unknownDestination(UUID)
  /// The request names no items.
  case noSources
}
