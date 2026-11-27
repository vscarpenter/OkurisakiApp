import Foundation
import Testing

@testable import OkurisakiKit

struct SendRequestTests {
  // Whole seconds, because the file stores ISO 8601 dates without fractions.
  private let createdAt = Date(timeIntervalSince1970: 1_800_000_000)

  @Test("Round-trips through JSON with every field intact")
  func roundTripsThroughJSON() throws {
    let request = SendRequest(
      id: UUID(),
      createdAt: createdAt,
      destinationID: UUID(),
      sources: ["/Users/me/Desktop/report.pdf", "/Users/me/Desktop/Photos"]
    )

    let decoded = try SendRequest.decode(from: request.jsonData())

    #expect(decoded == request)
  }

  // Pins the on-disk format, so a renamed key or a new date format can't drift on both
  // sides at once. An older extension still running must be readable by a newer host.
  @Test("Reads a literal version 1 file in the documented format")
  func readsDocumentedVersion1File() throws {
    let json = """
      {"version": 1, "id": "1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
       "createdAt": "2026-11-26T19:40:00Z",
       "destinationID": "6F1C0E4A-2B3C-4D5E-9F60-718293A4B5C6",
       "sources": ["/Users/me/Desktop/report.pdf"]}
      """

    let request = try SendRequest.decode(from: Data(json.utf8))

    #expect(request.version == 1)
    #expect(request.id == UUID(uuidString: "1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6"))
    #expect(request.createdAt == ISO8601DateFormatter().date(from: "2026-11-26T19:40:00Z"))
    #expect(request.destinationID == UUID(uuidString: "6F1C0E4A-2B3C-4D5E-9F60-718293A4B5C6"))
    #expect(request.sources == ["/Users/me/Desktop/report.pdf"])
  }

  @Test("Rejects a file whose version isn't 1")
  func rejectsUnknownVersion() {
    let json = """
      {"version": 2, "id": "1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
       "createdAt": "2026-11-26T19:40:00Z",
       "destinationID": "6F1C0E4A-2B3C-4D5E-9F60-718293A4B5C6",
       "sources": []}
      """

    #expect(throws: SendRequestError.unsupportedVersion(2)) {
      try SendRequest.decode(from: Data(json.utf8))
    }
  }
}
