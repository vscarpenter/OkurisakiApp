import Foundation

/// One "Send To" choice: the items selected in Finder and the destination picked for them.
///
/// The extension writes each request as a JSON file in the App Group container, then
/// wakes the host with a URL that carries only the request's ID. Paths stay out of the
/// URL, so the size of a selection never runs into a URL length limit.
///
/// ```swift
/// let request = SendRequest(
///   id: UUID(), createdAt: .now, destinationID: destination.id,
///   sources: ["/Users/me/Desktop/report.pdf"])
/// let data = try request.jsonData()
/// ```
public struct SendRequest: Codable, Equatable, Sendable {
  /// The file format this code writes and the only one it reads.
  public static let currentVersion = 1

  public let version: Int
  public let id: UUID
  public let createdAt: Date
  public let destinationID: UUID
  /// Absolute paths of the selected items, in Finder's order.
  public let sources: [String]

  public init(id: UUID, createdAt: Date, destinationID: UUID, sources: [String]) {
    self.version = Self.currentVersion
    self.id = id
    self.createdAt = createdAt
    self.destinationID = destinationID
    self.sources = sources
  }

  /// Checks the version before anything else, so a file in a future format fails
  /// with a clear error instead of being misread.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let version = try container.decode(Int.self, forKey: .version)
    guard version == Self.currentVersion else {
      throw SendRequestError.unsupportedVersion(version)
    }
    self.version = version
    self.id = try container.decode(UUID.self, forKey: .id)
    self.createdAt = try container.decode(Date.self, forKey: .createdAt)
    self.destinationID = try container.decode(UUID.self, forKey: .destinationID)
    self.sources = try container.decode([String].self, forKey: .sources)
  }

  /// Encodes the request the way it's stored on disk, with ISO 8601 dates.
  public func jsonData() throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(self)
  }

  /// Decodes a request file written by `jsonData()`.
  public static func decode(from data: Data) throws -> SendRequest {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(SendRequest.self, from: data)
  }
}

/// Why a request file couldn't be used.
public enum SendRequestError: Error, Equatable {
  /// The file came from a newer or unknown format.
  case unsupportedVersion(Int)
}
