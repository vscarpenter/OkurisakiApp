import Foundation

/// The `okurisaki://` URLs the extension opens to wake the host.
///
/// Any process on the Mac can open these URLs, so the host parses them strictly and
/// treats a parsed request ID only as a key into its own inbox.
///
/// ```swift
/// HandoffURL.send(requestID: request.id).url   // okurisaki://send?request=<uuid>
/// HandoffURL(url: incomingURL)                 // nil unless it's one of ours
/// ```
public enum HandoffURL: Equatable, Sendable {
  /// Run the request stored under this ID.
  case send(requestID: UUID)
  /// Open the settings window.
  case settings

  public static let scheme = "okurisaki"

  private static let sendHost = "send"
  private static let settingsHost = "settings"
  private static let requestQueryName = "request"

  public var url: URL {
    var components = URLComponents()
    components.scheme = Self.scheme
    switch self {
    case .send(let requestID):
      components.host = Self.sendHost
      components.queryItems = [
        URLQueryItem(name: Self.requestQueryName, value: requestID.uuidString)
      ]
    case .settings:
      components.host = Self.settingsHost
    }
    // Built only from constants and a UUID string, so it always forms a valid URL.
    return components.url!
  }

  /// Returns nil for anything that isn't exactly a URL this type builds.
  ///
  /// It parses the scheme, host, and request ID, then rebuilds the URL and requires
  /// an exact match. That rejects anything extra, such as a path, another query item,
  /// a fragment, user info, or a port, without a separate check for each.
  public init?(url: URL) {
    guard
      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      components.scheme == Self.scheme
    else { return nil }

    let parsed: HandoffURL
    switch components.host {
    case Self.sendHost:
      let value = components.queryItems?.first { $0.name == Self.requestQueryName }?.value
      guard let value, let requestID = UUID(uuidString: value) else { return nil }
      parsed = .send(requestID: requestID)
    case Self.settingsHost:
      parsed = .settings
    default:
      return nil
    }
    guard parsed.url.absoluteString == url.absoluteString else { return nil }
    self = parsed
  }
}
