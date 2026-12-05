import Testing
@testable import SocialSpecCore

@Test func userAgentNamesTheApp() {
    #expect(SocialSpecCore.userAgent.contains("/"))
    #expect(SocialSpecCore.userAgent.contains("+https://socialspec.org"))
}
