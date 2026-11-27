import Foundation

public struct LookupResult: Sendable {
    public let account: Account
    /// The server whose copy of the account this is, and so whose rel=me check `verifiedAt` reports.
    public let checkedBy: String
}

/// Looks the account up on the person's own server, then on the server the link was viewed through.
public enum AccountLookup {
    public static func lookup(_ ref: ProfileRef, using fetcher: Fetching) async -> LookupResult? {
        var attempts = [(server: ref.home, acct: ref.user)]
        if let viewed = ref.viewedOn { attempts.append((viewed, ref.acct)) }
        for attempt in attempts {
            var components = URLComponents()
            components.scheme = "https"
            components.host = attempt.server
            components.path = "/api/v1/accounts/lookup"
            components.queryItems = [URLQueryItem(name: "acct", value: attempt.acct)]
            guard let url = components.url else { continue }
            let response = await fetcher.get(url)
            guard response.status == 200, let body = response.body,
                  let account = try? Account.decoder.decode(Account.self, from: body) else { continue }
            return LookupResult(account: account, checkedBy: attempt.server)
        }
        return nil
    }
}
