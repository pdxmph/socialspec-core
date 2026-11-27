import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct AccountLookupTests {
    let json = StubResponse(body: fixture("account-mph.json"), contentType: "application/json")
    let remote = ProfileRef(user: "jane", home: "example.social", viewedOn: "hachyderm.io")

    @Test func decodesFieldsAndVerification() async throws {
        let stub = StubFetcher(["https://example.social/api/v1/accounts/lookup?acct=jane": json])
        let result = try #require(await AccountLookup.lookup(ProfileRef(user: "jane", home: "example.social", viewedOn: nil), using: stub))
        #expect(result.account.fields.count == 2)
        #expect(result.account.fields[0].verifiedAt != nil)
        #expect(result.account.fields[1].verifiedAt == nil)
        #expect(result.account.displayName == "Jane Example")
    }

    @Test func asksTheHomeServer() async throws {
        let stub = StubFetcher(["https://example.social/api/v1/accounts/lookup?acct=jane": json])
        let result = try #require(await AccountLookup.lookup(remote, using: stub))
        #expect(stub.requested.first?.absoluteString == "https://example.social/api/v1/accounts/lookup?acct=jane")
        #expect(result.checkedBy == "example.social")
    }

    @Test func fallsBackToViewingServer() async throws {
        let stub = StubFetcher([
            "https://example.social/api/v1/accounts/lookup?acct=jane": StubResponse(status: 500, body: ""),
            "https://hachyderm.io/api/v1/accounts/lookup?acct=jane@example.social": json,
        ])
        let result = try #require(await AccountLookup.lookup(remote, using: stub))
        #expect(result.checkedBy == "hachyderm.io")
    }

    @Test func notFoundIsNil() async {
        let stub = StubFetcher([:])
        #expect(await AccountLookup.lookup(remote, using: stub) == nil)
    }

    @Test func garbageJSONIsNil() async {
        let stub = StubFetcher(["https://example.social/api/v1/accounts/lookup?acct=jane": StubResponse(body: "<html>hi</html>", contentType: "text/html")])
        #expect(await AccountLookup.lookup(ProfileRef(user: "jane", home: "example.social", viewedOn: nil), using: stub) == nil)
    }

    @Test func verifiedAtWithNumericOffset() throws {
        let json = #"{"url":"u","acct":"a","display_name":"","note":"","fields":[{"name":"blog","value":"x","verified_at":"2026-11-12T06:23:27.615+00:00"}]}"#
        let a = try Account.decoder.decode(Account.self, from: Data(json.utf8))
        #expect(a.fields[0].verifiedAt != nil)
    }
}
