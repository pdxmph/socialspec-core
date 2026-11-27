import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct SiteProbeTests {
    let origin = URL(string: "https://mph.example")!

    @Test func findsAllThree() async {
        let stub = StubFetcher([
            "https://mph.example/.well-known/about.md": StubResponse(body: fixture("about.md"), contentType: "text/markdown"),
            "https://mph.example/.well-known/following.opml": StubResponse(body: fixture("following.opml"), contentType: "text/x-opml"),
            "https://mph.example/.well-known/contact.vcf": StubResponse(body: fixture("contact.vcf"), contentType: "text/vcard"),
            "https://mph.example/feed.xml": StubResponse(body: fixture("rss.xml"), contentType: "application/rss+xml"),
        ])
        let p = await Prober.probe(origin, using: stub)
        #expect(p.about != nil)
        #expect(p.aboutURL?.absoluteString == "https://mph.example/.well-known/about.md")
        #expect(p.following != nil)
        #expect(p.contact != nil)
        #expect(p.feedURL?.absoluteString == "https://mph.example/feed.xml")
        #expect(p.hasWellKnown)
    }

    @Test func htmlForEverythingSiteHasNothing() async {
        let html = StubResponse(body: fixture("everything.html"), contentType: "text/html")
        let paths = ["/.well-known/about.md", "/.well-known/following.opml", "/.well-known/contact.vcf", "/feed.xml", "/feed.json", "/"]
        let stub = StubFetcher(Dictionary(uniqueKeysWithValues: paths.map { ("https://mph.example\($0)", html) }))
        let p = await Prober.probe(origin, using: stub)
        #expect(!p.hasWellKnown)
        #expect(p.feedURL == nil)
    }

    @Test func aboutServedAsTextPlainCounts() async {
        let stub = StubFetcher(["https://mph.example/.well-known/about.md": StubResponse(body: "# Hi", contentType: "text/plain")])
        #expect(await Prober.probe(origin, using: stub).about == "# Hi")
    }

    @Test func aboutThatStartsWithTagIsRejected() async {
        let stub = StubFetcher(["https://mph.example/.well-known/about.md": StubResponse(body: "  <html>no</html>", contentType: "text/plain")])
        #expect(await Prober.probe(origin, using: stub).about == nil)
    }

    @Test func aboutServedAsHTMLIsRejected() async {
        let stub = StubFetcher(["https://mph.example/.well-known/about.md": StubResponse(body: "# Hi", contentType: "text/html")])
        #expect(await Prober.probe(origin, using: stub).about == nil)
    }

    @Test func jsonFeedWhenNoXML() async {
        let stub = StubFetcher(["https://mph.example/feed.json": StubResponse(body: fixture("feed.json"), contentType: "application/feed+json")])
        #expect(await Prober.probe(origin, using: stub).feedURL?.absoluteString == "https://mph.example/feed.json")
    }

    @Test func homepageAlternateLink() async {
        let stub = StubFetcher(["https://mph.example/": StubResponse(body: fixture("home-with-alternate.html"), contentType: "text/html")])
        #expect(await Prober.probe(origin, using: stub).feedURL?.absoluteString == "https://mph.example/atom.xml")
    }

    @Test func relativeFeedLinkResolvesAgainstFinalURL() async {
        let stub = StubFetcher(["https://mph.example/": StubResponse(body: fixture("home-with-alternate.html"), contentType: "text/html", finalURL: "https://www.x.test/")])
        #expect(await Prober.probe(origin, using: stub).feedURL?.absoluteString == "https://www.x.test/atom.xml")
    }

    @Test func badVCardAndOPMLAreRejected() async {
        let stub = StubFetcher([
            "https://mph.example/.well-known/following.opml": StubResponse(body: "<rss></rss>"),
            "https://mph.example/.well-known/contact.vcf": StubResponse(body: "FN:Nope"),
        ])
        let p = await Prober.probe(origin, using: stub)
        #expect(p.following == nil)
        #expect(p.contact == nil)
    }

    @Test func feedKindDetects() {
        #expect(Sniff.feedKind(fixture("rss.xml")) == .xml)
        #expect(Sniff.feedKind(fixture("atom.xml")) == .xml)
        #expect(Sniff.feedKind(#"<?xml version="1.0"?><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"></rdf:RDF>"#) == .xml)
        #expect(Sniff.feedKind(fixture("feed.json")) == .json)
        #expect(Sniff.feedKind(fixture("everything.html")) == nil)
        #expect(Sniff.feedKind(#"{"version":"1"}"#) == nil)
        #expect(Sniff.feedKind("") == nil)
    }
}
