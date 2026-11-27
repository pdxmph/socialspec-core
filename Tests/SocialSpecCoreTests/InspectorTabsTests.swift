import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct InspectorTabsTests {
    let o = URL(string: "https://x.test")!

    @Test func aboutAndFeed() {
        #expect(SiteProbe(origin: o, about: "# x", feedURL: o).tabs == [.blog, .about])
    }

    @Test func allFourInOrder() {
        #expect(SiteProbe(origin: o, about: "a", following: "f", contact: "c", feedURL: o).tabs == [.blog, .about, .following, .contact])
    }

    @Test func none() {
        #expect(SiteProbe(origin: o).tabs.isEmpty)
    }
}
