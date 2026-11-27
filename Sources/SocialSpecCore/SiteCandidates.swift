import Foundation

/// A site the profile links to, as an origin with no path (`https://mph.example`).
public struct SiteCandidate: Equatable, Sendable {
    public let origin: URL
    /// The account's server confirmed a rel=me link back from this site.
    public let verified: Bool
}

/// A profile link to a page that isn't a site root (`https://jane.example/blog`), searched for a feed
/// when no site root has SocialSpec files or a feed.
public struct PageLink: Equatable, Sendable {
    public let url: URL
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

    /// Hosts whose pages are profiles or tip jars, not someone's writing.
    static let notABlog: Set<String> = [
        "github.com", "gitlab.com", "codeberg.org", "sr.ht", "linkedin.com", "x.com", "twitter.com",
        "instagram.com", "facebook.com", "bsky.app", "threads.net", "keybase.io", "ko-fi.com",
        "patreon.com", "paypal.me", "buymeacoffee.com", "linktr.ee", "youtube.com", "tiktok.com",
    ]

    /// The profile's links to pages that aren't site roots, verified first. Skips other social profiles
    /// (`/@user`, `/users/…`) and the hosts in `notABlog`.
    public static func pages(from account: Account, max: Int = 4) -> [PageLink] {
        var order: [URL] = []
        var verified: [URL: Bool] = [:]
        func add(_ href: String, _ isVerified: Bool) {
            guard rootOrigin(href) == nil, let url = pageURL(href) else { return }
            if verified[url] == nil { order.append(url) }
            verified[url] = (verified[url] ?? false) || isVerified
        }
        for field in account.fields {
            for href in HTMLText.links(in: field.value) { add(href, field.verifiedAt != nil) }
        }
        for href in HTMLText.links(in: account.note, skippingClasses: ["mention", "hashtag"]) { add(href, false) }
        let links = order.map { PageLink(url: $0, verified: verified[$0] ?? false) }
        return (links.filter(\.verified) + links.filter { !$0.verified }).prefix(max).map { $0 }
    }

    static func pageURL(_ href: String) -> URL? {
        guard var components = URLComponents(string: href),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host?.lowercased(), !host.isEmpty else { return nil }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if notABlog.contains(bare) { return nil }
        let first = components.path.split(separator: "/").first.map(String.init) ?? ""
        if first.hasPrefix("@") || first == "users" { return nil }
        components.scheme = "https"
        components.host = host
        components.fragment = nil
        return components.url
    }

    /// `https://host[:port]` for any page URL.
    static func origin(of url: URL) -> URL? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        var origin = URLComponents()
        origin.scheme = "https"
        origin.host = host
        origin.port = url.port
        return origin.url
    }

    /// The same host, counting `www.` as the same site.
    static func sameSite(_ a: URL, _ b: URL) -> Bool {
        func bare(_ u: URL) -> String? {
            guard let h = u.host()?.lowercased() else { return nil }
            return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
        }
        return bare(a) != nil && bare(a) == bare(b)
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
