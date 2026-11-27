import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct ParserTests {
    @Test func frontMatterSplits() {
        let fm = FrontMatter.split("---\nsummary: \"Hi\"\nname: 'Mike'\n---\nBody")
        #expect(fm.meta == ["summary": "Hi", "name": "Mike"])
        #expect(fm.body == "Body")
    }

    @Test func frontMatterWithBOM() {
        #expect(FrontMatter.split("\u{FEFF}---\r\nsummary: x\r\n---\r\nBody").meta["summary"] == "x")
    }

    @Test func unclosedFrontMatterIsAllBody() {
        let input = "---\nsummary: x\nno end"
        let fm = FrontMatter.split(input)
        #expect(fm.meta.isEmpty)
        #expect(fm.body == input)
    }

    @Test func noFrontMatter() {
        #expect(FrontMatter.split("# Title").body == "# Title")
    }

    @Test func vcardUnfoldsAndUnescapes() {
        let props = VCard.parse("BEGIN:VCARD\r\nNOTE:line one\\nline\r\n  two\\, ok\r\nEND:VCARD")
        #expect(props.first { $0.name == "NOTE" }?.value == "line one\nline two, ok")
    }

    @Test func vcardGroupedNames() {
        let p = VCard.parse("item1.EMAIL;TYPE=work:a@b.test").first
        #expect(p?.name == "EMAIL")
        #expect(p?.params["TYPE"] == "work")
        #expect(p?.value == "a@b.test")
    }

    @Test func contactCardFromFixture() {
        let card = ContactCard(vcard: fixture("contact.vcf"))
        #expect(card.name == "Jane Example")
        let labels = card.rows.map(\.label)
        #expect(labels == ["Name", "Organization", "Title", "Email · preferred", "Email", "Phone", "Website", "Mastodon", "Address", "Note"])
        #expect(card.rows.first { $0.label == "Phone" }?.value == "+1-555-0100")
        #expect(card.rows.first { $0.label == "Address" }?.value == "1 Main St, Portland, OR, 97201, USA")
        #expect(card.rows.first { $0.label == "Email · preferred" }?.link?.absoluteString == "mailto:jane@example.test")
    }

    @Test func contactCardDedupesSocialProfiles() {
        let card = ContactCard(vcard: fixture("contact.vcf"))
        #expect(card.rows.filter { $0.label == "Mastodon" }.count == 1)
    }

    @Test func opmlGroupsByFolder() throws {
        let doc = try #require(OPML.parse(fixture("following.opml")))
        #expect(doc.title == "Jane's following")
        #expect(doc.groups.map(\.heading) == [nil, "Friends"])
        #expect(doc.groups.map(\.entries.count) == [1, 2])
        #expect(doc.count == 3)
        #expect(doc.groups[1].entries[0].name == "Ann's Notes")
        #expect(doc.groups[1].entries[1].name == "bob.test")
        #expect(doc.groups[1].entries[1].site?.absoluteString == "https://bob.test")
    }

    @Test func brokenOPMLIsNil() {
        #expect(OPML.parse("<opml><body><outline") == nil)
    }
}
