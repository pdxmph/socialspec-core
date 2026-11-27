import Foundation

/// A site the profile links to, as an origin with no path (`https://mph.example`).
public struct SiteCandidate: Equatable, Sendable {
    public let origin: URL
    /// The account's server confirmed a rel=me link back from this site.
    public let verified: Bool
}

/// The profile's links to site roots, verified ones first. A link to `github.com/you` is not your site.
public enum SiteCandidates {
    public static func from(_ account: Account, max: Int = 4) -> [SiteCandidate] {
        var order: [URL] = []
        var verified: [URL: Bool] = [:]
        func add(_ href: String, _ isVerified: Bool) {
            guard let origin = rootOrigin(href) else { return }
            if verified[origin] == nil { order.append(origin) }
            verified[origin] = (verified[origin] ?? false) || isVerified
        }
        for field in account.fields {
            for href in HTMLText.links(in: field.value) { add(href, field.verifiedAt != nil) }
        }
        for href in HTMLText.links(in: account.note, skippingClasses: ["mention", "hashtag"]) { add(href, false) }

        let candidates = order.map { SiteCandidate(origin: $0, verified: verified[$0] ?? false) }
        // Stable: verified first, otherwise in the order the profile lists them.
        return (candidates.filter(\.verified) + candidates.filter { !$0.verified }).prefix(max).map { $0 }
    }

    static func rootOrigin(_ href: String) -> URL? {
        guard let components = URLComponents(string: href),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host?.lowercased(), !host.isEmpty,
              components.query == nil,
              components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).isEmpty else { return nil }
        var origin = URLComponents()
        // App Transport Security blocks cleartext requests, so probe http sites over https.
        origin.scheme = "https"
        origin.host = host
        origin.port = components.port
        return origin.url
    }
}
