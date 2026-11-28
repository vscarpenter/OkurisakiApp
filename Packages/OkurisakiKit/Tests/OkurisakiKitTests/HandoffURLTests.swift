import Foundation
import Testing

@testable import OkurisakiKit

struct HandoffURLTests {
  private let id = UUID(uuidString: "1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6")!

  @Test("Send builds okurisaki://send?request=<uuid>")
  func sendBuildsURL() {
    let url = HandoffURL.send(requestID: id).url

    #expect(url.absoluteString == "okurisaki://send?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6")
  }

  @Test("Settings builds okurisaki://settings")
  func settingsBuildsURL() {
    #expect(HandoffURL.settings.url.absoluteString == "okurisaki://settings")
  }

  @Test("Parse reads the URLs it builds")
  func parseReadsValidURLs() {
    #expect(HandoffURL(url: HandoffURL.send(requestID: id).url) == .send(requestID: id))
    #expect(HandoffURL(url: HandoffURL.settings.url) == .settings)
  }

  @Test(
    "Parse rejects URLs that aren't Okurisaki requests",
    arguments: [
      "https://send?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
      "okurisaki://delete?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
      "okurisaki://send",
      "okurisaki://send?request=",
      "okurisaki://send?request=../x",
      "okurisaki://send?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6/../../x",
      "okurisaki://send/extra?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
      "okurisaki://send?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6&extra=1",
      "okurisaki://send?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6#fragment",
      "okurisaki://someone@send?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
      "okurisaki://send:8080?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
      "okurisaki://settings?request=1D3E8F4A-5B6C-4D7E-8F90-A1B2C3D4E5F6",
    ]
  )
  func parseRejectsOtherURLs(_ text: String) throws {
    let url = try #require(URL(string: text))

    #expect(HandoffURL(url: url) == nil)
  }
}
