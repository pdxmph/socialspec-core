import Testing
@testable import SocialSpecCore

@Test func userAgentNamesTheApp() {
    #expect(SocialSpecCore.userAgent.wholeMatch(of: /^[^\/ ]+\/[^ ]+ \(\+https:\/\/socialspec\.org\)$/) != nil)
    #expect(SocialSpecCore.userAgent.contains("+https://socialspec.org"))
}
