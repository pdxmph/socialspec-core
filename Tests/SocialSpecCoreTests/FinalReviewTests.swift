import Foundation
import Testing
@testable import SocialSpecCore

/// Tests for the final review's findings before 0.1.0.
@Suite struct FinalReviewTests {
    let base = URL(string: "https://x.test/feed.xml")!

    func rss(_ item: String) -> String {
        """
        <?xml version="1.0"?>
        <rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/" xmlns:media="http://search.yahoo.com/mrss/" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:foo="http://foo.test/">
        <channel><title>T</title><link>https://x.test/</link><item>\(item)</item></channel></rss>
        """
    }

    func atom(_ entry: String) -> String {
        """
        <?xml version="1.0"?>
        <feed xmlns="http://www.w3.org/2005/Atom"><title>T</title><id>f</id>
        <entry><title>E</title><id>e1</id><link rel="alternate" href="https://x.test/1"/>\(entry)</entry></feed>
        """
    }

    // 1. namespaces on content/description/summary
    @Test func mediaContentDoesNotClobberContentEncoded() throws {
        let feed = try #require(FeedParser.parse(rss("<title>A</title><content:encoded><![CDATA[<p>Full</p>]]></content:encoded><media:content url=\"https://x.test/a.jpg\"/>"), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>Full</p>")
    }

    @Test func mediaContentKeepsDescriptionAsContentHTML() throws {
        let feed = try #require(FeedParser.parse(rss("<title>A</title><description>&lt;p&gt;Desc&lt;/p&gt;</description><media:content url=\"https://x.test/a.jpg\"/>"), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>Desc</p>")
    }

    @Test func mediaDescriptionAndItunesSummaryDoNotReplaceDescription() throws {
        let feed = try #require(FeedParser.parse(rss("<title>A</title><description>Real description</description><media:description>Media</media:description><itunes:summary>Podcast</itunes:summary>"), baseURL: base))
        #expect(feed.items[0].summary == "Real description")
        #expect(feed.items[0].contentHTML == "Real description")
    }

    @Test func emptyNeverOverwritesNonEmpty() throws {
        let feed = try #require(FeedParser.parse(rss("<title>A</title><description>Keep me</description><description></description>"), baseURL: base))
        #expect(feed.items[0].summary == "Keep me")
    }

    // 2. foreign id
    @Test func foreignIdDoesNotReplaceGuid() throws {
        let feed = try #require(FeedParser.parse(rss("<title>A</title><guid>g1</guid><foo:id>999</foo:id>"), baseURL: base))
        #expect(feed.items[0].id == "g1")
        #expect(feed.items[0].url?.absoluteString.hasSuffix("/999") != true)
    }

    @Test func foreignIdDoesNotFabricateUrl() throws {
        let feed = try #require(FeedParser.parse(rss("<title>A</title><foo:id>999</foo:id>"), baseURL: base))
        #expect(feed.items[0].url == nil)
    }

    // 3. product token
    @Test func productTokenSanitizes() {
        #expect(SocialSpecCore.productToken("SocialSpec Inspector") == "SocialSpecInspector")
        #expect(SocialSpecCore.productToken("") == "SocialSpecCore")
        #expect(SocialSpecCore.productToken("   ") == "SocialSpecCore")
        #expect(SocialSpecCore.productToken("a-b.c_d1") == "a-b.c_d1")
        #expect(SocialSpecCore.productToken("Café/Reader") == "CafReader")
    }

    // 5. Atom text content is escaped
    @Test func atomTextContentIsEscaped() throws {
        let feed = try #require(FeedParser.parse(atom("<content type=\"text\">a &lt; b\n\nline</content>"), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>a &lt; b</p><p>line</p>")
    }

    @Test func atomUntypedContentIsEscaped() throws {
        let feed = try #require(FeedParser.parse(atom("<content>a &lt; b</content>"), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>a &lt; b</p>")
    }

    @Test func atomTextSummaryFallbackIsEscaped() throws {
        let feed = try #require(FeedParser.parse(atom("<summary>x &lt;b&gt; y</summary>"), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>x &lt;b&gt; y</p>")
    }

    @Test func atomHtmlContentUnchanged() throws {
        let feed = try #require(FeedParser.parse(atom("<content type=\"html\">&lt;p&gt;Hi&lt;/p&gt;</content>"), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>Hi</p>")
    }

    // 6. prefixed xhtml
    @Test func prefixedXhtmlUsesLocalNamesAndUnwraps() throws {
        let entry = "<content type=\"xhtml\"><x:div xmlns:x=\"http://www.w3.org/1999/xhtml\"><x:p>Hi <x:b>there</x:b><x:br/></x:p></x:div></content>"
        let feed = try #require(FeedParser.parse(atom(entry), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>Hi <b>there</b><br></p>")
    }

    @Test func unwrapSkipsOnlyTheWrappingDiv() throws {
        let entry = "<content type=\"xhtml\"><div xmlns=\"http://www.w3.org/1999/xhtml\"><div>inner</div><p>after</p></div></content>"
        let feed = try #require(FeedParser.parse(atom(entry), baseURL: base))
        #expect(feed.items[0].contentHTML == "<div>inner</div><p>after</p>")
    }

    @Test func unwrapDoesNotJoinSeparateDivs() throws {
        let entry = "<content type=\"xhtml\"><div xmlns=\"http://www.w3.org/1999/xhtml\"><p>a</p></div><div xmlns=\"http://www.w3.org/1999/xhtml\"><p>b</p></div></content>"
        let feed = try #require(FeedParser.parse(atom(entry), baseURL: base))
        #expect(feed.items[0].contentHTML == "<p>a</p><div><p>b</p></div>")
    }
}
