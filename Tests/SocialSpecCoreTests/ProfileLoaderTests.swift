import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct ProfileLoaderTests {
    let ref = ProfileRef(user: "jane", home: "example.social", viewedOn: nil)
    let lookupURL = "https://example.social/api/v1/accounts/lookup?acct=jane"

    /// An account whose fields link to the given roots, in order.
    func account(_ sites: [(String, Bool)]) -> StubResponse {
        let fields = sites.map { href, v in
            #"{"name":"x","value":"<a href=\"\#(href)\">x</a>","verified_at":\#(v ? "\"2026-10-01T00:00:00Z\"" : "null")}"#
        }.joined(separator: ",")
        return StubResponse(body: #"{"url":"https://example.social/@jane","acct":"jane","display_name":"Jane","note":"","fields":[\#(fields)]}"#,
                            contentType: "application/json")
    }

    func loader(_ routes: [String: StubResponse], now: @escaping @Sendable () -> Date = Date.init) -> (ProfileLoader, StubFetcher) {
        let stub = StubFetcher(routes)
        return (ProfileLoader(fetcher: stub, cache: ProbeCache(now: now)), stub)
    }

    @Test func picksFirstSiteWithWellKnown() async throws {
        let (l, _) = loader([
            lookupURL: account([("https://one.test/", false), ("https://two.test/", false)]),
            "https://one.test/feed.xml": StubResponse(body: fixture("rss.xml")),
            "https://two.test/.well-known/about.md": StubResponse(body: "# Two"),
        ])
        guard case .found(let p) = await l.load(ref) else { Issue.record("not found"); return }
        #expect(p.site.origin.absoluteString == "https://two.test")
    }

    @Test func feedOnlyFallback() async {
        let (l, _) = loader([
            lookupURL: account([("https://one.test/", false), ("https://two.test/", false)]),
            "https://two.test/feed.xml": StubResponse(body: fixture("rss.xml")),
        ])
        guard case .found(let p) = await l.load(ref) else { Issue.record("not found"); return }
        #expect(p.site.origin.absoluteString == "https://two.test")
        #expect(!p.site.hasWellKnown)
    }

    @Test func nothingNamesCheckedSites() async {
        let (l, _) = loader([lookupURL: account([("https://one.test/", false), ("https://two.test/", false)])])
        guard case .nothing(let checked) = await l.load(ref) else { Issue.record("expected nothing"); return }
        #expect(checked.map(\.absoluteString) == ["https://one.test", "https://two.test"])
    }

    @Test func noRootLinks() async {
        let (l, _) = loader([lookupURL: account([("https://github.com/jane", true)])])
        guard case .noSites = await l.load(ref) else { Issue.record("expected noSites"); return }
    }

    @Test func lookupFails() async {
        let (l, _) = loader([:])
        guard case .accountNotFound = await l.load(ref) else { Issue.record("expected accountNotFound"); return }
    }

    @Test func trustVerifiedNamesServer() async {
        let (l, _) = loader([
            lookupURL: account([("https://one.test/", true)]),
            "https://one.test/.well-known/about.md": StubResponse(body: "# One"),
        ])
        guard case .found(let p) = await l.load(ref) else { Issue.record("not found"); return }
        #expect(p.trust == .verified(by: "example.social"))
        #expect(p.trust.line == "verified by example.social")
    }

    @Test func trustBacklink() async {
        let (l, _) = loader([
            lookupURL: account([("https://one.test/", false)]),
            "https://one.test/.well-known/contact.vcf": StubResponse(body: "BEGIN:VCARD\nSOCIALPROFILE:HTTPS://EXAMPLE.SOCIAL/@JANE\nEND:VCARD"),
        ])
        guard case .found(let p) = await l.load(ref) else { Issue.record("not found"); return }
        #expect(p.trust == .backlink)
        #expect(p.trust.line == "site links back to this account")
    }

    @Test func trustUnverified() async {
        let (l, _) = loader([
            lookupURL: account([("https://one.test/", false)]),
            "https://one.test/.well-known/about.md": StubResponse(body: "# One"),
        ])
        guard case .found(let p) = await l.load(ref) else { Issue.record("not found"); return }
        #expect(p.trust.line == "linked from profile, not verified")
    }

    @Test func cacheServesWithinTTL() async {
        final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 0) }
        let clock = Clock()
        let (l, stub) = loader([
            lookupURL: account([("https://one.test/", false)]),
            "https://one.test/.well-known/about.md": StubResponse(body: "# One"),
        ], now: { clock.now })
        let about = "https://one.test/.well-known/about.md"
        _ = await l.load(ref)
        clock.now = Date(timeIntervalSince1970: 5 * 3600)
        _ = await l.load(ref)
        #expect(stub.requested.filter { $0.absoluteString == about }.count == 1)
        clock.now = Date(timeIntervalSince1970: 7 * 3600)
        _ = await l.load(ref)
        #expect(stub.requested.filter { $0.absoluteString == about }.count == 2)
    }
}
