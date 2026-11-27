import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct AboutDocumentTests {
    let file = URL(string: "https://x.test/.well-known/about.md")!

    @Test func summaryFromFrontMatter() {
        let doc = AboutDocument(about: fixture("about.md"), fileURL: file)
        #expect(doc.summary == "Writer and gardener in Portland.")
        #expect(!doc.markdown.contains("summary:"))
    }

    @Test func resolvesRelativeImageAgainstFileURL() {
        let doc = AboutDocument(about: "![me](../me.jpg)", fileURL: file)
        #expect(doc.markdown == "![me](https://x.test/me.jpg)")
        #expect(doc.imageURLs.map(\.absoluteString) == ["https://x.test/me.jpg"])
    }

    @Test func resolvesRelativeLinks() {
        #expect(AboutDocument(about: "[cv](/cv)", fileURL: file).markdown == "[cv](https://x.test/cv)")
    }

    @Test func keepsAbsoluteAndMailto() {
        let md = "[a](https://y.test/a) [m](mailto:me@y.test)"
        #expect(AboutDocument(about: md, fileURL: file).markdown == md)
    }

    @Test func dropsOtherSchemesKeepingText() {
        #expect(AboutDocument(about: "[click](javascript:alert(1))", fileURL: file).markdown == "click")
    }

    @Test func capsImagesAtTwelve() {
        let md = (1...14).map { "![i\($0)](/i\($0).png)" }.joined(separator: "\n")
        let doc = AboutDocument(about: md, fileURL: file)
        #expect(doc.imageURLs.count == 12)
        #expect(doc.markdown.contains("[i13](https://x.test/i13.png)"))
        #expect(!doc.markdown.contains("![i13]"))
    }

    @Test func dropsRawHTML() {
        let doc = AboutDocument(about: "Hi\n\n<script>alert(1)</script>\n\n<form action=\"x\"><input></form>\n\nBye <b>bold</b>", fileURL: file)
        #expect(!doc.markdown.contains("<script"))
        #expect(!doc.markdown.contains("<form"))
        #expect(!doc.markdown.contains("<input"))
        #expect(doc.markdown.contains("Hi"))
        #expect(doc.markdown.contains("Bye"))
    }
}
