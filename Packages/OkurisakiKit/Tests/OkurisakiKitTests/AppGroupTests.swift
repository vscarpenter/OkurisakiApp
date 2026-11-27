import Testing

@testable import OkurisakiKit

struct AppGroupTests {
  @Test("Keeps a valid identifier")
  func keepsValidIdentifier() throws {
    let group = try AppGroup(identifier: "ABCDE12345.com.example.okurisaki")

    #expect(group.identifier == "ABCDE12345.com.example.okurisaki")
  }

  @Test("Throws missingIdentifier for a missing or empty value", arguments: [nil, ""] as [String?])
  func rejectsMissingIdentifier(_ value: String?) {
    #expect(throws: AppGroupError.missingIdentifier) {
      try AppGroup(identifier: value)
    }
  }

  @Test("Throws missingTeamID when DEVELOPMENT_TEAM was empty at build time")
  func rejectsMissingTeamID() {
    #expect(throws: AppGroupError.missingTeamID) {
      try AppGroup(identifier: ".com.example.okurisaki")
    }
  }
}
