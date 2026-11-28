import Testing
@testable import SocialSpecCore

@Suite struct IntentInputTests {
    @Test func takesTheGivenTextFirst() {
        #expect(IntentInput.text(given: " @mph@hachyderm.io ", clipboard: "https://x.social/@y") == "@mph@hachyderm.io")
    }

    @Test func fallsBackToTheClipboard() {
        #expect(IntentInput.text(given: nil, clipboard: "https://hachyderm.io/@mph\n") == "https://hachyderm.io/@mph")
        #expect(IntentInput.text(given: "   ", clipboard: "@a@b.social") == "@a@b.social")
    }

    @Test func nothingWhenBothAreEmpty() {
        #expect(IntentInput.text(given: nil, clipboard: nil) == nil)
        #expect(IntentInput.text(given: "", clipboard: " \n") == nil)
    }
}
