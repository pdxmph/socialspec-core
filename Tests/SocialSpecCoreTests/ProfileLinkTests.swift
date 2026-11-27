import Testing
@testable import SocialSpecCore

@Suite struct ProfileLinkTests {
    @Test func localProfile() {
        #expect(ProfileLink.parse("https://hachyderm.io/@mph") == ProfileRef(user: "mph", home: "hachyderm.io", viewedOn: nil))
    }

    @Test func remoteProfileSeenFromHome() {
        #expect(ProfileLink.parse("https://hachyderm.io/@jane@example.social")
                == ProfileRef(user: "jane", home: "example.social", viewedOn: "hachyderm.io"))
    }

    @Test func profileSubpaths() {
        let expected = ProfileRef(user: "mph", home: "mastodon.social", viewedOn: nil)
        #expect(ProfileLink.parse("https://mastodon.social/@mph/with_replies") == expected)
        #expect(ProfileLink.parse("https://mastodon.social/@mph/") == expected)
    }

    @Test func usersPath() {
        #expect(ProfileLink.parse("https://mastodon.social/users/mph") == ProfileRef(user: "mph", home: "mastodon.social", viewedOn: nil))
    }

    @Test func bareHandle() {
        let expected = ProfileRef(user: "mph", home: "hachyderm.io", viewedOn: nil)
        #expect(ProfileLink.parse("@mph@hachyderm.io") == expected)
        #expect(ProfileLink.parse("mph@hachyderm.io") == expected)
        #expect(ProfileLink.parse("  @mph@hachyderm.io\n") == expected)
    }

    @Test func handleInsideText() {
        #expect(ProfileLink.parse("Check out https://hachyderm.io/@mph on Mastodon")?.user == "mph")
    }

    @Test func hostCaseFolds() {
        #expect(ProfileLink.parse("https://Hachyderm.IO/@mph")?.home == "hachyderm.io")
    }

    @Test func postLinkGivesItsAuthor() {
        #expect(ProfileLink.parse("https://hachyderm.io/@mph/113456789")
                == ProfileRef(user: "mph", home: "hachyderm.io", viewedOn: nil))
    }

    @Test func remotePostLinkGivesItsAuthorOnTheirOwnServer() {
        #expect(ProfileLink.parse("https://mastodon.social/@mph@hachyderm.io/113456789")
                == ProfileRef(user: "mph", home: "hachyderm.io", viewedOn: "mastodon.social"))
    }

    @Test func activityPubPostLinkGivesItsAuthor() {
        #expect(ProfileLink.parse("https://hachyderm.io/users/mph/statuses/113456789")
                == ProfileRef(user: "mph", home: "hachyderm.io", viewedOn: nil))
    }

    @Test func notAProfile() {
        #expect(ProfileLink.parse("https://example.com/blog/post") == nil)
        #expect(ProfileLink.parse("hello") == nil)
        #expect(ProfileLink.parse("") == nil)
    }

    @Test func firstParsableInputWins() {
        #expect(ProfileLink.parse(["hello", "https://hachyderm.io/@mph"])?.user == "mph")
    }
}
