import Foundation
import Testing
@testable import SocialSpecCore

/// When no site has SocialSpec files or a feed at its root, look further for a feed.
@Suite struct FeedSearchTests {
    let ref = ProfileRef(user: "jane", home: "example.social", viewedOn: nil)
    let lookupURL = "https://example.social/api/v1/accounts/lookup?acct=jane"

    func account(fields: [(String, Bool)], note: String = "") -> StubResponse {
        let f = fields.map { href, v in
            #"{"name":"x","value":"<a href=\"\#(href)\">x</a>","verified_at":\#(v ? "\"2026-10-01T00:00:00Z\"" : "null")}"#
        }.joined(separator: ",")
        return StubResponse(body: #"{"url":"https://example.social/@jane","acct":"jane","display_name":"Jane","note":"\#(note)","fields":[\#(f)]}"#,
                            contentType: "application/json")
    }

    func html(_ head: String, _ body: String = "") -> StubResponse {
        StubResponse(body: "<html><head>\(head)</head><body>\(body)</body></html>", contentType: "text/html")
    }

    func load(_ routes: [String: StubResponse]) async -> ProfileOutcome {
        await ProfileLoader(fetcher: StubFetcher(routes), cache: ProbeCache()).load(ref)
    }

    // MARK: profile links that aren't site roots

    @Test func pagesKeepNonRootLinksVerifiedFirst() {
        let account = Account(url: "https://example.social/@jane", acct: "jane", displayName: "", note: "",
                              fields: [
                                .init(name: "a", value: #"<a href="https://one.test/">x</a>"#, verifiedAt: nil),
                                .init(name: "b", value: #"<a href="http://two.test/blog">x</a>"#, verifiedAt: nil),
                                .init(name: "c", value: #"<a href="https://github.com/jane">x</a>"#, verifiedAt: nil),
                                .init(name: "d", value: #"<a href="https://three.test/writing/">x</a>"#, verifiedAt: Date()),
                              ])
        #expect(SiteCandidates.pages(from: account) == [
            PageLink(url: URL(string: "https://three.test/writing/")!, verified: true),
            PageLink(url: URL(string: "https://two.test/blog")!, verified: false),
        ])
    }

    // MARK: the homepage's own blog links

    @Test func homepageBlogLinksOnTheSameSite() {
        let page = """
        <link rel="me" href="https://www.one.test/blog/"><link rel="me" href="https://elsewhere.test/">
        <a href="/posts/">Posts</a><a href="/about/">About</a><a href="https://other.test/blog/">x</a>
        """
        #expect(Prober.blogPages(in: page, base: URL(string: "https://one.test/")!).map(\.absoluteString)
                == ["https://www.one.test/blog/", "https://one.test/posts/"])
    }

    @Test func feedFoundThroughTheHomepagesBlogLink() async {
        let out = await load([
            lookupURL: account(fields: [("https://one.test/", true)]),
            "https://one.test/": html(#"<link rel="me" href="https://one.test/blog/">"#),
            "https://one.test/blog/": html(#"<link rel="alternate" type="application/rss+xml" href="https://cdn.one.test/blog/feed/">"#),
        ])
        guard case .found(let p) = out else { Issue.record("expected found, got \(out)"); return }
        #expect(p.site.feedURL?.absoluteString == "https://cdn.one.test/blog/feed/")
        #expect(p.site.origin.absoluteString == "https://one.test")
        #expect(p.trust == .verified(by: "example.social"))
    }

    @Test func wwwBlogLinkShowsTheSiteTheProfileNamed() async {
        let out = await load([
            lookupURL: account(fields: [("https://one.test/", false)]),
            "https://one.test/": html(#"<a href="https://www.one.test/blog/">Blog</a>"#),
            "https://www.one.test/blog/": html(#"<link rel="alternate" type="application/rss+xml" href="/blog/feed/">"#),
        ])
        guard case .found(let p) = out else { Issue.record("expected found, got \(out)"); return }
        #expect(p.site.origin.absoluteString == "https://one.test")
        #expect(p.site.feedURL?.absoluteString == "https://www.one.test/blog/feed/")
    }

    @Test func feedFoundThroughANonRootProfileLink() async {
        let out = await load([
            lookupURL: account(fields: [("https://two.test/blog", false)]),
            "https://two.test/blog": html(#"<link rel="alternate" type="application/atom+xml" href="/blog/atom.xml">"#),
        ])
        guard case .found(let p) = out else { Issue.record("expected found, got \(out)"); return }
        #expect(p.site.feedURL?.absoluteString == "https://two.test/blog/atom.xml")
        #expect(p.site.origin.absoluteString == "https://two.test")
        #expect(p.trust == .unverified)
    }

    @Test func aProfileLinkThatIsItselfAFeed() async {
        let out = await load([
            lookupURL: account(fields: [("https://two.test/posts/index.xml", false)]),
            "https://two.test/posts/index.xml": StubResponse(body: fixture("rss.xml"), contentType: "application/rss+xml"),
        ])
        guard case .found(let p) = out else { Issue.record("expected found, got \(out)"); return }
        #expect(p.site.feedURL?.absoluteString == "https://two.test/posts/index.xml")
    }

    @Test func commonRootFeedPaths() async {
        for path in ["/feed/", "/rss.xml", "/atom.xml", "/index.xml"] {
            let stub = StubFetcher(["https://one.test\(path)": StubResponse(body: fixture("rss.xml"))])
            #expect(await Prober.probe(URL(string: "https://one.test")!, using: stub).feedURL?.absoluteString
                    == "https://one.test\(path)", "\(path)")
        }
    }

    @Test func aGuessedPathThatRedirectsToAnotherSiteIsNotTheirFeed() async {
        let stub = StubFetcher(["https://one.test/feed/": StubResponse(body: fixture("rss.xml"),
                                                                       finalURL: "https://club.test/calendar.rss")])
        #expect(await Prober.probe(URL(string: "https://one.test")!, using: stub).feedURL == nil)
    }

    @Test func aGuessedPathOnTheWwwSiteCounts() async {
        let stub = StubFetcher(["https://one.test/feed.xml": StubResponse(body: fixture("rss.xml"),
                                                                          finalURL: "https://www.one.test/feed.xml")])
        #expect(await Prober.probe(URL(string: "https://one.test")!, using: stub).feedURL?.absoluteString
                == "https://www.one.test/feed.xml")
    }

    @Test func onlyAGitHubLinkIsStillNoSites() async {
        let out = await load([lookupURL: account(fields: [("https://github.com/jane", false)])])
        guard case .noSites = out else { Issue.record("expected noSites, got \(out)"); return }
    }

    @Test func socialSpecFilesStillWinOverAFeedFoundFurtherAway() async {
        let out = await load([
            lookupURL: account(fields: [("https://two.test/blog", true), ("https://one.test/", false)]),
            "https://two.test/blog": html(#"<link rel="alternate" type="application/rss+xml" href="/feed/">"#),
            "https://one.test/.well-known/about.md": StubResponse(body: "# One"),
        ])
        guard case .found(let p) = out else { Issue.record("expected found, got \(out)"); return }
        #expect(p.site.origin.absoluteString == "https://one.test")
    }
}
