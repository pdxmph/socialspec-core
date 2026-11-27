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
}
