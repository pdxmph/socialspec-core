import Foundation
import Testing
@testable import SocialSpecCore

/// Tests for the final review's Critical and Important findings.
@Suite struct ReviewFixTests {
    let file = URL(string: "https://x.test/.well-known/about.md")!

    // 1. about.md can't freeze the sheet
    @Test func unclosedScriptTagsAreLinear() {
        let hostile = String(repeating: "<script>", count: 8_000)
        let start = Date()
        _ = AboutDocument(about: hostile, fileURL: file)
        #expect(Date().timeIntervalSince(start) < 0.5)
    }

    @Test func unclosedScriptDropsTheRest() {
        let doc = AboutDocument(about: "Hi\n\n<script>alert(1)\n\nmore", fileURL: file)
        #expect(doc.markdown == "Hi")
    }

    @Test func longAboutIsCapped() {
        let doc = AboutDocument(about: String(repeating: "word ", count: 100_000), fileURL: file)
        #expect(doc.markdown.utf8.count <= 200_500)
        #expect(doc.truncated)
    }

    @Test func parsedSiteBuildsEverythingOnce() {
        let site = SiteProbe(origin: URL(string: "https://x.test")!, about: "# Hi", aboutURL: file,
                             following: fixture("following.opml"), contact: fixture("contact.vcf"))
        let parsed = ParsedSite(site)
        #expect(parsed.about?.markdown == "# Hi")
        #expect(parsed.following?.count == 3)
        #expect(parsed.contact?.name == "Jane Example")
    }

    // 2. links from remote content only open http(s), mailto, tel
    @Test func allowlist() {
        #expect(SafeURL.allowed(URL(string: "https://a.test")!))
        #expect(SafeURL.allowed(URL(string: "mailto:a@b.test")!))
        #expect(SafeURL.allowed(URL(string: "tel:+15550100")!))
        #expect(!SafeURL.allowed(URL(string: "shortcuts://run-shortcut?name=x")!))
        #expect(!SafeURL.allowed(URL(string: "file:///Applications/Calculator.app")!))
        #expect(!SafeURL.allowed(URL(string: "javascript:alert(1)")!))
    }

    @Test func referenceDefinitionsAreFiltered() {
        let doc = AboutDocument(about: "[a][l] [b][r]\n\n[l]: shortcuts://run-shortcut?name=x\n[r]: /cv", fileURL: file)
        #expect(!doc.markdown.contains("shortcuts:"))
        #expect(doc.markdown.contains("[r]: https://x.test/cv"))
    }

    @Test func referenceImagesBecomeLinks() {
        let doc = AboutDocument(about: "![me][pic]\n\n[pic]: https://tracker.test/p.gif", fileURL: file)
        #expect(!doc.markdown.contains("![me]"))
        #expect(doc.imageURLs.isEmpty)
    }

    @Test func vcardURLWithOtherSchemeHasNoLink() {
        let card = ContactCard(vcard: "BEGIN:VCARD\nURL:shortcuts://run-shortcut?name=x\nEND:VCARD")
        #expect(card.rows.first { $0.label == "Website" }?.link == nil)
    }

    @Test func feedAndOPMLDropOtherSchemes() throws {
        let feed = try #require(FeedParser.parse("<rss><channel><link>file:///etc</link><item><title>T</title><link>shortcuts://x</link></item></channel></rss>",
                                                 baseURL: URL(string: "https://x.test/feed.xml")!))
        #expect(feed.home == nil)
        #expect(feed.items[0].url == nil)
        let opml = try #require(OPML.parse(#"<opml><body><outline text="x" xmlUrl="shortcuts://a" htmlUrl="file:///b"/></body></opml>"#))
        #expect(opml.groups.first?.entries.first?.site == nil)
        #expect(opml.groups.first?.entries.first?.feed == nil)
    }

    // 3. images are decoded small
    @Test func thumbnailIsBounded() throws {
        let png = try #require(ImageDecoding.testPNG(width: 3000, height: 2000))
        let image = try #require(ImageDecoding.thumbnail(png, maxPixels: 1600))
        #expect(max(image.width, image.height) <= 1600)
        #expect(ImageDecoding.thumbnail(Data("not an image".utf8), maxPixels: 1600) == nil)
    }

    // 4. nothing cached to disk
    @Test func defaultFetcherDoesNotCache() {
        #expect(URLSessionFetcher().session.configuration.urlCache == nil)
        #expect(URLSessionFetcher().session.configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
    }

    // 5. feed paths are tried at the same time
    @Test func feedSearchRunsInParallel() async {
        let slow = Duration.milliseconds(300)
        let stub = StubFetcher([
            "https://p.test/feed.xml": StubResponse(status: 404, body: "", delay: slow),
            "https://p.test/feed.json": StubResponse(status: 404, body: "", delay: slow),
            "https://p.test/": StubResponse(body: fixture("home-with-alternate.html"), contentType: "text/html", delay: slow),
        ])
        let start = Date()
        let url = await Prober.findFeed(base: "https://p.test", using: stub)
        #expect(url?.absoluteString == "https://p.test/atom.xml")
        #expect(Date().timeIntervalSince(start) < 0.55)
    }

    @Test func feedSearchStillPrefersFeedXML() async {
        let stub = StubFetcher([
            "https://p.test/feed.xml": StubResponse(body: fixture("rss.xml"), delay: .milliseconds(200)),
            "https://p.test/feed.json": StubResponse(body: fixture("feed.json")),
        ])
        #expect(await Prober.findFeed(base: "https://p.test", using: stub)?.absoluteString == "https://p.test/feed.xml")
    }

    // 6. network failures aren't cached or reported as "nothing found"
    @Test func failedProbeIsNotCached() async {
        let stub = StubFetcher([:], networkFailure: true)
        let cache = ProbeCache()
        let origin = URL(string: "https://down.test")!
        let first = await cache.probe(origin, using: stub)
        #expect(first.hadNetworkFailure)
        let count = stub.requested.count
        _ = await cache.probe(origin, using: stub)
        #expect(stub.requested.count > count)
    }

    @Test func unreachableServerSaysSo() async {
        let ref = ProfileRef(user: "jane", home: "example.social", viewedOn: nil)
        let loader = ProfileLoader(fetcher: StubFetcher([:], networkFailure: true), cache: ProbeCache())
        let outcome = await loader.load(ref)
        guard case .unreachable(let host) = outcome else { Issue.record("expected unreachable"); return }
        #expect(host == "example.social")
        #expect(outcome.message(for: ref) == "Couldn't reach example.social. Check your connection and try again.")
    }

    @Test func unreachableSitesSaySo() async {
        let ref = ProfileRef(user: "jane", home: "example.social", viewedOn: nil)
        let account = #"{"url":"https://example.social/@jane","acct":"jane","display_name":"J","note":"","fields":[{"name":"x","value":"<a href=\"https://down.test/\">x</a>","verified_at":null}]}"#
        let stub = StubFetcher(["https://example.social/api/v1/accounts/lookup?acct=jane": StubResponse(body: account)], networkFailure: true)
        let outcome = await ProfileLoader(fetcher: stub, cache: ProbeCache()).load(ref)
        guard case .unreachable(let host) = outcome else { Issue.record("expected unreachable, got \(outcome)"); return }
        #expect(host == "down.test")
    }

    // 7. http sites are probed over https
    @Test func httpOriginsUpgrade() {
        #expect(SiteCandidates.rootOrigin("http://x.test/")?.absoluteString == "https://x.test")
    }

    // 8. backlink is an exact match
    @Test func backlinkNeedsExactAccount() async {
        let ref = ProfileRef(user: "jan", home: "mastodon.social", viewedOn: nil)
        let account = #"{"url":"https://mastodon.social/@jan","acct":"jan","display_name":"J","note":"","fields":[{"name":"x","value":"<a href=\"https://jane.test/\">x</a>","verified_at":null}]}"#
        let stub = StubFetcher([
            "https://mastodon.social/api/v1/accounts/lookup?acct=jan": StubResponse(body: account),
            "https://jane.test/.well-known/contact.vcf": StubResponse(body: "BEGIN:VCARD\nSOCIALPROFILE:https://mastodon.social/@jane\nEND:VCARD"),
        ])
        guard case .found(let p) = await ProfileLoader(fetcher: stub, cache: ProbeCache()).load(ref) else { Issue.record("not found"); return }
        #expect(p.trust == .unverified)
    }

    @Test func backlinkMatchesNormalisedURLOrHandle() async {
        let ref = ProfileRef(user: "jane", home: "mastodon.social", viewedOn: nil)
        let account = #"{"url":"https://mastodon.social/@jane","acct":"jane","display_name":"J","note":"","fields":[{"name":"x","value":"<a href=\"https://jane.test/\">x</a>","verified_at":null}]}"#
        for value in ["SOCIALPROFILE:HTTPS://Mastodon.Social/@jane/", "IMPP:@jane@mastodon.social", "X-SOCIALPROFILE;TYPE=mastodon:jane@mastodon.social"] {
            let stub = StubFetcher([
                "https://mastodon.social/api/v1/accounts/lookup?acct=jane": StubResponse(body: account),
                "https://jane.test/.well-known/contact.vcf": StubResponse(body: "BEGIN:VCARD\n\(value)\nEND:VCARD"),
            ])
            guard case .found(let p) = await ProfileLoader(fetcher: stub, cache: ProbeCache()).load(ref) else { Issue.record("not found"); return }
            #expect(p.trust == .backlink, "\(value)")
        }
    }

    // 9. more link shapes
    @Test func handleInsideSentence() {
        #expect(ProfileLink.parse("Check out @jane@mastodon.social on Mastodon") == ProfileRef(user: "jane", home: "mastodon.social", viewedOn: nil))
    }

    @Test func httpsLinkWrappedInCustomScheme() {
        let expected = ProfileRef(user: "jane", home: "mastodon.social", viewedOn: nil)
        #expect(ProfileLink.parse("ivory://open?url=https://mastodon.social/@jane") == expected)
        #expect(ProfileLink.parse("ivory://open?url=https%3A%2F%2Fmastodon.social%2F%40jane") == expected)
    }
}
