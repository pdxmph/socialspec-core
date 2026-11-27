import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct SiteCandidatesTests {
    func account(note: String = "", fields: [(String, Bool)]) -> Account {
        let fieldJSON = fields.map { href, verified in
            """
            {"name":"x","value":"<a href=\\"\(href)\\" rel=\\"me\\">x</a>","verified_at":\(verified ? "\"2026-10-01T00:00:00Z\"" : "null")}
            """
        }.joined(separator: ",")
        let noteJSON = note.replacingOccurrences(of: "\"", with: "\\\"")
        let json = """
        {"url":"https://s.test/@a","acct":"a","display_name":"A","note":"\(noteJSON)","fields":[\(fieldJSON)]}
        """
        return try! Account.decoder.decode(Account.self, from: Data(json.utf8))
    }

    @Test func verifiedFirst() throws {
        let a = try Account.decoder.decode(Account.self, from: Data(fixture("account-mph.json").utf8))
        #expect(SiteCandidates.from(a) == [
            SiteCandidate(origin: URL(string: "https://mph.example")!, verified: true),
            SiteCandidate(origin: URL(string: "https://blog.example")!, verified: false),
        ])
    }

    @Test func skipsNonRootLinks() {
        let a = account(fields: [("https://github.com/mph", true), ("https://x.test/?a=1", false), ("https://x.test/page", false)])
        #expect(SiteCandidates.from(a).isEmpty)
    }

    @Test func keepsRootWithSlash() {
        #expect(SiteCandidates.from(account(fields: [("https://x.test/", false)])).map(\.origin.absoluteString) == ["https://x.test"])
    }

    @Test func skipsMentionsAndHashtags() {
        let note = #"<a class="u-url mention" href="https://hachyderm.io/">@a</a> <a href="https://tags.test/" class="mention hashtag">#x</a>"#
        #expect(SiteCandidates.from(account(note: note, fields: [])).isEmpty)
    }

    @Test func dedupesKeepingVerified() {
        let note = #"<a href="https://x.test/">x</a>"#
        #expect(SiteCandidates.from(account(note: note, fields: [("https://x.test", true)]))
                == [SiteCandidate(origin: URL(string: "https://x.test")!, verified: true)])
    }

    @Test func capsAtFour() {
        let a = account(fields: (1...6).map { ("https://s\($0).test/", false) })
        #expect(SiteCandidates.from(a).count == 4)
    }

    @Test func ignoresOtherSchemes() {
        #expect(SiteCandidates.from(account(fields: [("mailto:a@b.test", false), ("ftp://x.test/", false)])).isEmpty)
    }

    @Test func plainTextDecodesEntities() {
        #expect(HTMLText.plain("<p>Tom &amp; Jerry&#39;s</p>") == "Tom & Jerry's")
        #expect(HTMLText.plain("a&#x2014;b &lt;tag&gt;  \n spaced") == "a—b <tag> spaced")
    }

    @Test func plainTextTruncates() {
        let long = String(repeating: "word ", count: 100)
        let text = HTMLText.plain(long, max: 20)
        #expect(text.count <= 20)
        #expect(text.hasSuffix("…"))
    }
}
