import Foundation
import Testing

@testable import OkurisakiKit

struct RequestValidatorTests {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let inbox = Destination(label: "Inbox", path: "/Users/me/Inbox")
  private let existing: Set<String> = ["/Users/me/Desktop/a.pdf", "/Users/me/Desktop/b.pdf"]

  private var store: DestinationStore {
    DestinationStore(destinations: [inbox])
  }

  private var validator: RequestValidator {
    let existing = existing
    return RequestValidator(fileExists: { existing.contains($0) })
  }

  private func makeRequest(
    age: TimeInterval = 5,
    destinationID: UUID? = nil,
    sources: [String] = ["/Users/me/Desktop/a.pdf"]
  ) -> SendRequest {
    SendRequest(
      id: UUID(),
      createdAt: now.addingTimeInterval(-age),
      destinationID: destinationID ?? inbox.id,
      sources: sources)
  }

  @Test("Rejects a request older than the maximum age")
  func rejectsRequestOlderThanMaxAge() {
    let request = makeRequest(age: RequestValidator.defaultMaxAge + 1)

    #expect(throws: RequestValidationError.expired) {
      try validator.validate(request, against: store, now: now)
    }
  }

  @Test("Rejects a request dated more than a minute in the future")
  func rejectsRequestDatedInTheFuture() {
    let request = makeRequest(age: -(RequestValidator.allowedClockSkew + 1))

    #expect(throws: RequestValidationError.datedInTheFuture) {
      try validator.validate(request, against: store, now: now)
    }
  }

  @Test("Accepts a request exactly at the maximum age")
  func acceptsRequestExactlyAtMaxAge() throws {
    let request = makeRequest(age: RequestValidator.defaultMaxAge)

    let validated = try validator.validate(request, against: store, now: now)

    #expect(validated.id == request.id)
  }

  @Test("Accepts a request dated exactly the allowed clock skew ahead")
  func acceptsRequestExactlyAtClockSkew() throws {
    let request = makeRequest(age: -RequestValidator.allowedClockSkew)

    let validated = try validator.validate(request, against: store, now: now)

    #expect(validated.id == request.id)
  }

  // The extension always writes absolute paths. A relative one would resolve against
  // the host's working folder, so it counts as missing even if a file matches.
  @Test("A relative source counts as missing")
  func relativeSourceCountsAsMissing() throws {
    let validator = RequestValidator(fileExists: { _ in true })
    let request = makeRequest(sources: ["/Users/me/Desktop/a.pdf", "etc/hosts"])

    let validated = try validator.validate(request, against: store, now: now)

    #expect(validated.sources == ["/Users/me/Desktop/a.pdf"])
    #expect(validated.missingSources == ["etc/hosts"])
  }

  @Test("Rejects a destination that isn't in the store")
  func rejectsUnknownDestination() {
    let unknown = UUID()
    let request = makeRequest(destinationID: unknown)

    #expect(throws: RequestValidationError.unknownDestination(unknown)) {
      try validator.validate(request, against: store, now: now)
    }
  }

  @Test("Rejects a request with no sources")
  func rejectsRequestWithNoSources() {
    let request = makeRequest(sources: [])

    #expect(throws: RequestValidationError.noSources) {
      try validator.validate(request, against: store, now: now)
    }
  }

  @Test("Lists missing sources without rejecting the request")
  func listsMissingSourcesWithoutRejecting() throws {
    let request = makeRequest(sources: [
      "/Users/me/Desktop/a.pdf", "/Users/me/Desktop/gone.pdf", "/Users/me/Desktop/b.pdf",
    ])

    let validated = try validator.validate(request, against: store, now: now)

    #expect(validated.sources == ["/Users/me/Desktop/a.pdf", "/Users/me/Desktop/b.pdf"])
    #expect(validated.missingSources == ["/Users/me/Desktop/gone.pdf"])
  }

  @Test("Accepts a valid request, including one a few seconds in the future")
  func acceptsValidRequest() throws {
    let request = makeRequest(age: -5)

    let validated = try validator.validate(request, against: store, now: now)

    #expect(validated.id == request.id)
    #expect(validated.destination == inbox)
    #expect(validated.sources == ["/Users/me/Desktop/a.pdf"])
    #expect(validated.missingSources.isEmpty)
  }
}

@Test("The default existence check counts a broken symbolic link as found")
func brokenSymbolicLinkCountsAsFound() throws {
  let folder = FileManager.default.temporaryDirectory
    .appending(path: "RequestValidatorTests-\(UUID().uuidString)", directoryHint: .isDirectory)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  let link = folder.appending(path: "broken link").path(percentEncoded: false)
  try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "/nowhere/at/all")
  let inbox = Destination(label: "Inbox", path: "/Users/me/Inbox")
  let request = SendRequest(
    id: UUID(), createdAt: .now, destinationID: inbox.id, sources: [link])

  let validated = try RequestValidator().validate(
    request, against: DestinationStore(destinations: [inbox]), now: .now)

  #expect(validated.sources == [link])
  #expect(validated.missingSources.isEmpty)
}
