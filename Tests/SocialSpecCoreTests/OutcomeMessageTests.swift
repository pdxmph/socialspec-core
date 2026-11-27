import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct OutcomeMessageTests {
    let ref = ProfileRef(user: "jane", home: "example.social", viewedOn: nil)

    @Test func notAProfile() {
        #expect(InspectorMessage.notAProfile(["https://x.test/post", "y"]) == "This doesn't look like a Mastodon profile link:\nhttps://x.test/post")
        #expect(InspectorMessage.notAProfile([]) == "Nothing was shared.")
    }

    @Test func outcomes() {
        #expect(ProfileOutcome.accountNotFound.message(for: ref) == "Couldn't find that account on example.social.")
        #expect(ProfileOutcome.noSites.message(for: ref) == "This profile doesn't link to a website.")
        let checked = [URL(string: "https://one.test")!, URL(string: "https://www.two.test")!]
        #expect(ProfileOutcome.nothing(checked: checked).message(for: ref) == "No SocialSpec files or feed on one.test, www.two.test.")
    }
}
