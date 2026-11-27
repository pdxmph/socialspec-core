import Foundation
import Testing
@testable import SocialSpecCore

/// What a share sheet hands over for a link, in each form macOS and iOS use.
@Suite struct SharedItemTests {
    let link = "https://hachyderm.io/@mph/113456789"

    @Test func aURL() { #expect(SharedItem.text(from: URL(string: link)!) == link) }
    @Test func anNSURL() { #expect(SharedItem.text(from: NSURL(string: link)!) == link) }
    @Test func aString() { #expect(SharedItem.text(from: link) == link) }
    @Test func utf8Bytes() { #expect(SharedItem.text(from: Data(link.utf8)) == link) }
    @Test func urlDataRepresentation() {
        #expect(SharedItem.text(from: URL(string: link)!.dataRepresentation) == link)
    }
    @Test func attributedText() { #expect(SharedItem.text(from: NSAttributedString(string: link)) == link) }
    @Test func emptyOrUnknownIsNil() {
        #expect(SharedItem.text(from: "  ") == nil)
        #expect(SharedItem.text(from: 42) == nil)
        #expect(SharedItem.text(from: Data([0xff, 0xfe, 0x00])) == nil)
    }
}
