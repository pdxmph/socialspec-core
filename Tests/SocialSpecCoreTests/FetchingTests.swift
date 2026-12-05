import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct FetchingTests {
    let fetcher = URLSessionFetcher(session: StubURLProtocol.session())

    @Test func sendsUserAgent() async {
        StubURLProtocol.set("https://ua.test/x", .response(status: 200, headers: [:], body: Data("ok".utf8)))
        _ = await fetcher.get(URL(string: "https://ua.test/x")!)
        #expect(StubURLProtocol.headers(for: "https://ua.test/x")?["User-Agent"] == SocialSpecCore.userAgent)
    }

    @Test func callerUserAgentIsIgnored() async {
        StubURLProtocol.set("https://ua2.test/x", .response(status: 200, headers: [:], body: Data("ok".utf8)))
        let app = URLSessionFetcher(userAgent: "SocialReader/1.0 (+https://socialspec.org)", session: StubURLProtocol.session())
        _ = await app.get(URL(string: "https://ua2.test/x")!, headers: ["User-Agent": "Evil/1"])
        #expect(StubURLProtocol.headers(for: "https://ua2.test/x")?["User-Agent"] == "SocialReader/1.0 (+https://socialspec.org)")
    }

    @Test func capsBodyAtTwoMegabytes() async {
        StubURLProtocol.set("https://big.test/x", .response(status: 200, headers: [:], body: Data(count: 2_000_001)))
        let r = await fetcher.get(URL(string: "https://big.test/x")!)
        #expect(r.status == 0)
        #expect(r.body == nil)
    }

    @Test func bodyAtTheCapIsKept() async {
        StubURLProtocol.set("https://edge.test/x", .response(status: 200, headers: [:], body: Data(count: 2_000_000)))
        let r = await fetcher.get(URL(string: "https://edge.test/x")!)
        #expect(r.status == 200)
        #expect(r.body?.count == 2_000_000)
    }

    @Test func timesOutAsMissing() async {
        StubURLProtocol.set("https://slow.test/x", .hang)
        let quick = URLSessionFetcher(timeout: 0.2, session: StubURLProtocol.session())
        let start = Date()
        let r = await quick.get(URL(string: "https://slow.test/x")!)
        #expect(r.status == 0)
        #expect(Date().timeIntervalSince(start) < 1)
    }

    @Test func reportsFinalURLAfterRedirect() async {
        StubURLProtocol.set("http://a.test/x", .redirect(to: "https://a.test/x"))
        StubURLProtocol.set("https://a.test/x", .response(status: 200, headers: [:], body: Data("hi".utf8)))
        let r = await fetcher.get(URL(string: "http://a.test/x")!)
        #expect(r.finalURL.absoluteString == "https://a.test/x")
        #expect(r.text == "hi")
    }

    @Test func contentTypeWithoutParameters() async {
        StubURLProtocol.set("https://ct.test/x", .response(status: 200, headers: ["Content-Type": "Text/HTML; charset=utf-8"], body: Data()))
        let r = await fetcher.get(URL(string: "https://ct.test/x")!)
        #expect(r.contentType == "text/html")
    }

    @Test func latin1Fallback() async {
        StubURLProtocol.set("https://l1.test/x", .response(status: 200, headers: [:], body: Data([0x63, 0x61, 0x66, 0xE9])))
        let r = await fetcher.get(URL(string: "https://l1.test/x")!)
        #expect(r.text == "café")
    }

    @Test func sendsCustomHeaders() async {
        StubURLProtocol.set("https://hdr.test/x", .response(status: 200, headers: [:], body: Data("ok".utf8)))
        _ = await fetcher.get(URL(string: "https://hdr.test/x")!, headers: ["Accept": "text/markdown"])
        #expect(StubURLProtocol.headers(for: "https://hdr.test/x")?["Accept"] == "text/markdown")
    }

    @Test func userAgentOverridesSessionDefault() async {
        StubURLProtocol.set("https://ua2.test/x", .response(status: 200, headers: [:], body: Data("ok".utf8)))
        let ua = "SocialReader/1.0 (+https://socialspec.org)"
        let f = URLSessionFetcher(userAgent: ua, session: StubURLProtocol.session())
        _ = await f.get(URL(string: "https://ua2.test/x")!)
        #expect(StubURLProtocol.headers(for: "https://ua2.test/x")?["User-Agent"] == ua)
    }

    @Test func returnsLowercasedHeaders() async {
        StubURLProtocol.set("https://etag.test/x", .response(status: 200, headers: ["ETag": "\"abc\""], body: Data("ok".utf8)))
        let r = await fetcher.get(URL(string: "https://etag.test/x")!)
        #expect(r.headers["etag"] == "\"abc\"")
    }

    @Test func notModifiedIsNotFailure() async {
        StubURLProtocol.set("https://nm.test/x", .response(status: 304, headers: [:], body: Data()))
        let r = await fetcher.get(URL(string: "https://nm.test/x")!, headers: ["If-None-Match": "\"abc\""])
        #expect(r.status == 304)
        #expect(r.isNotModified)
        #expect(r.body?.isEmpty ?? true)
    }
}
