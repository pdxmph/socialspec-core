import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct FeedTests {
    let base = URL(string: "https://mph.example/feed.xml")!

    @Test func parsesRSS() throws {
        let feed = try #require(FeedParser.parse(fixture("rss.xml"), baseURL: base))
        #expect(feed.title == "Jane's Blog")
        #expect(feed.home?.absoluteString == "https://mph.example/")
        #expect(feed.items.count == 2)
        #expect(feed.items[0].title == "Spring planting")
        #expect(feed.items[0].summary == "Peas & beans.")
        #expect(feed.items[0].date == Date(timeIntervalSince1970: 1_794_301_200))
    }

    @Test func parsesAtom() throws {
        let feed = try #require(FeedParser.parse(fixture("atom.xml"), baseURL: URL(string: "https://ann.test/atom.xml")!))
        #expect(feed.title == "Ann's Notes")
        #expect(feed.home?.absoluteString == "https://ann.test/")
        #expect(feed.items.first?.url?.absoluteString == "https://ann.test/hello")
        #expect(feed.items.first?.summary == "An atom entry.")
        #expect(feed.items.first?.date != nil)
    }

    @Test func parsesJSONFeed() throws {
        let feed = try #require(FeedParser.parse(fixture("feed.json"), baseURL: URL(string: "https://bob.test/feed.json")!))
        #expect(feed.title == "Bob")
        #expect(feed.items.first?.title == "JSON item")
        #expect(feed.items.first?.summary == "Body text")
        #expect(feed.items.first?.date != nil)
    }

    @Test func rssDatesBothFormats() throws {
        let feed = try #require(FeedParser.parse(fixture("rss.xml"), baseURL: base))
        #expect(feed.items[1].date == Date(timeIntervalSince1970: 1_794_211_200))
    }

    @Test func relativeItemLinksResolve() throws {
        let feed = try #require(FeedParser.parse(fixture("rss.xml"), baseURL: base))
        #expect(feed.items[0].url?.absoluteString == "https://mph.example/p/1")
    }

    @Test func capsAtFifteen() throws {
        let items = (1...40).map { "<item><title>t\($0)</title><link>https://x.test/\($0)</link></item>" }.joined()
        let feed = try #require(FeedParser.parse("<rss><channel><title>x</title>\(items)</channel></rss>", baseURL: base))
        #expect(feed.items.count == 15)
    }

    @Test func titleStemDropsTitle() throws {
        let feed = try #require(FeedParser.parse(fixture("rss.xml"), baseURL: base))
        #expect(feed.items[1].title == nil)
        #expect(feed.items[1].summary == "Went for a walk and saw a heron")
    }

    @Test func summaryIsPlainTextAndShort() throws {
        let long = String(repeating: "<b>word</b> ", count: 200)
        let feed = try #require(FeedParser.parse("<rss><channel><item><title>T</title><description><![CDATA[\(long)]]></description></item></channel></rss>", baseURL: base))
        let summary = try #require(feed.items.first?.summary)
        #expect(!summary.contains("<"))
        #expect(summary.count <= 280)
    }

    @Test func malformedFeedIsNil() {
        #expect(FeedParser.parse("<rss><channel><item><title>T", baseURL: base) == nil)
        #expect(FeedParser.parse("{\"version\": \"https://jsonfeed.org/version/1\", \"items\": [", baseURL: base) == nil)
    }

    @Test func rssContentEncodedWins() throws {
        let xml = """
        <rss xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel><item><title>T</title><link>https://x.test/1</link>\
        <description>short</description><content:encoded><![CDATA[<p>Full <em>markup</em></p>]]></content:encoded></item></channel></rss>
        """
        let feed = try #require(FeedParser.parse(xml, baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>Full <em>markup</em></p>")
        #expect(feed.items[0].summary == "short")
        // description alone is used when there is no content:encoded
        let rss = try #require(FeedParser.parse(fixture("rss.xml"), baseURL: base))
        #expect(rss.items[0].contentHTML == "<p>Peas &amp; beans.</p>")
    }

    @Test func atomXhtmlContent() throws {
        let feed = try #require(FeedParser.parse(fixture("atom-xhtml.xml"), baseURL: URL(string: "https://x.test/atom")!))
        #expect(feed.items[0].contentHTML == "<p>Hello <b>there</b> &amp; welcome.</p>")
        #expect(feed.items[0].summary == "Hello there & welcome.")
    }

    @Test func jsonTextOnlyBecomesParagraphs() throws {
        let feed = try #require(FeedParser.parse(fixture("feed-text-only.json"), baseURL: URL(string: "https://t.test/feed.json")!))
        #expect(feed.items[0].contentHTML == "<p>a &amp; b</p><p>c</p>")
        let html = try #require(FeedParser.parse(fixture("feed.json"), baseURL: URL(string: "https://bob.test/feed.json")!))
        #expect(html.items[0].contentHTML == "<p>Body <b>text</b></p>")
        #expect(html.items[0].id == "1")
    }

    @Test func idsStableWithoutGuid() throws {
        let a = try #require(FeedParser.parse(fixture("rss-noguid.xml"), baseURL: URL(string: "https://n.test/feed")!))
        let b = try #require(FeedParser.parse(fixture("rss-noguid.xml"), baseURL: URL(string: "https://n.test/feed")!))
        #expect(a.items.map(\.id) == b.items.map(\.id))
        #expect(a.items[0].id == "https://n.test/a")
        #expect(a.items[1].id.hasPrefix("sha256:"))
        #expect(a.items[1].id.count == "sha256:".count + 64)
        #expect(a.items[0].id != a.items[1].id)
    }

    @Test func atomIdUsed() throws {
        let feed = try #require(FeedParser.parse(fixture("atom-xhtml.xml"), baseURL: URL(string: "https://x.test/atom")!))
        #expect(feed.items[0].id == "urn:entry:1")
    }

    @Test func jsonIdsDecodeLeniently() throws {
        func ids(_ id: String) throws -> String {
            let json = "{\"version\":\"https://jsonfeed.org/version/1.1\",\"items\":[{\"id\":\(id),\"url\":\"https://j.test/1\"}]}"
            let feed = try #require(FeedParser.parse(json, baseURL: URL(string: "https://j.test/feed.json")!))
            return feed.items[0].id
        }
        #expect(try ids("42") == "42")
        #expect(try ids("null") == "https://j.test/1")
        #expect(try ids("{\"x\":1}") == "https://j.test/1")
    }
}
