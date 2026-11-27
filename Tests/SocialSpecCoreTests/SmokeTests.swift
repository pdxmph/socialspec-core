import Testing
@testable import SocialSpecCore

@Test func userAgentNamesTheApp() {
    #expect(SocialSpecCore.userAgent.hasPrefix("SocialSpecInspector/"))
    #expect(SocialSpecCore.userAgent.contains("+https://socialspec.org"))
}
