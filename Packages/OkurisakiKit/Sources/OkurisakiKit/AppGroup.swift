import Foundation

/// The App Group container that the host and the extension share.
///
/// The build writes the group identifier into each target's Info.plist under
/// `infoKey`, from `OKURISAKI_APP_GROUP` in `Config/Base.xcconfig`. Reading it at run
/// time keeps the Team ID out of the source code.
///
/// ```swift
/// let inbox = try AppGroup.fromMainBundle().requestInbox()
/// ```
public struct AppGroup: Sendable {
  /// The Info.plist key that holds the group identifier.
  public static let infoKey = "OkurisakiAppGroup"

  public let identifier: String

  public init(identifier: String?) throws(AppGroupError) {
    guard let identifier, !identifier.isEmpty else { throw .missingIdentifier }
    // The build forms the identifier as "<team>.<bundle ID>", so a leading dot means
    // DEVELOPMENT_TEAM was empty, usually because Config/Local.xcconfig is missing.
    guard !identifier.hasPrefix(".") else { throw .missingTeamID }
    self.identifier = identifier
  }

  /// Reads the identifier from the running target's Info.plist.
  public static func fromMainBundle() throws(AppGroupError) -> AppGroup {
    try AppGroup(identifier: Bundle.main.object(forInfoDictionaryKey: infoKey) as? String)
  }

  /// The inbox inside the group container. Throws if the system returns no container.
  /// On macOS it returns a URL even for a group this process isn't entitled to, so a
  /// bad entitlement shows up later, as a failed read or write.
  public func requestInbox() throws(AppGroupError) -> RequestInbox {
    RequestInbox(folder: try container().appending(path: "Requests", directoryHint: .isDirectory))
  }

  /// The destinations file inside the group container. It may not exist yet.
  public func destinationsFile() throws(AppGroupError) -> URL {
    try container().appending(path: DestinationStore.fileName)
  }

  private func container() throws(AppGroupError) -> URL {
    guard
      let container = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: identifier)
    else { throw .containerUnavailable(identifier) }
    return container
  }
}

/// Why the shared container couldn't be found.
public enum AppGroupError: Error, Equatable {
  /// The Info.plist has no group identifier.
  case missingIdentifier
  /// The identifier was built without a Team ID.
  case missingTeamID
  /// The system wouldn't give this process the group's container.
  case containerUnavailable(String)
}
