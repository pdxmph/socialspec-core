import Foundation

/// What a site publishes: any of the three SocialSpec files, and a feed.
public struct SiteProbe: Sendable, Codable {
    public let origin: URL
    public var about: String?
    /// Where about.md was finally served from, for resolving its relative links.
    public var aboutURL: URL?
    public var following: String?
    public var contact: String?
    public var feedURL: URL?
    /// At least one request failed at the network level (offline, timeout, too big), so this probe may be incomplete.
    public var hadNetworkFailure = false
    /// Every request failed at the network level: the site couldn't be reached at all.
    public var unreachable = false

    public init(origin: URL, about: String? = nil, aboutURL: URL? = nil, following: String? = nil,
                contact: String? = nil, feedURL: URL? = nil) {
        self.origin = origin
        self.about = about
        self.aboutURL = aboutURL
        self.following = following
        self.contact = contact
        self.feedURL = feedURL
    }

    public var hasWellKnown: Bool { about != nil || following != nil || contact != nil }
}

public enum Prober {
    public static func probe(_ origin: URL, using fetcher: Fetching) async -> SiteProbe {
        let base = origin.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        func url(_ path: String) -> URL { URL(string: base + path)! }

        async let about = fetcher.get(url("/.well-known/about.md"))
        async let following = fetcher.get(url("/.well-known/following.opml"))
        async let contact = fetcher.get(url("/.well-known/contact.vcf"))
        async let feed = findFeedDetailed(base: base, using: fetcher)

        var probe = SiteProbe(origin: origin)
        let a = await about
        if a.status == 200, let text = a.text, !text.isEmpty, !Sniff.looksHTML(a) {
            probe.about = text
            probe.aboutURL = a.finalURL
        }
        let f = await following
        if f.status == 200, let text = f.text, Sniff.isOPML(text) { probe.following = text }
        let c = await contact
        if c.status == 200, let text = c.text, Sniff.isVCard(text) { probe.contact = text }
        let (feedURL, feedStatuses) = await feed
        probe.feedURL = feedURL
        let statuses = [a.status, f.status, c.status] + feedStatuses
        probe.hadNetworkFailure = statuses.contains(0)
        probe.unreachable = statuses.allSatisfy { $0 == 0 }
        return probe
    }

    static func findFeed(base: String, using fetcher: Fetching) async -> URL? {
        await findFeedDetailed(base: base, using: fetcher).url
    }

    /// Tries /feed.xml, /feed.json and the homepage's alternate link at the same time, preferring them in that order.
    static func findFeedDetailed(base: String, using fetcher: Fetching) async -> (url: URL?, statuses: [Int]) {
        async let xml = fetcher.get(URL(string: base + "/feed.xml")!)
        async let json = fetcher.get(URL(string: base + "/feed.json")!)
        async let homePage = fetcher.get(URL(string: base + "/")!)
        let results = await [xml, json, homePage]
        let statuses = results.map(\.status)
        for r in results.prefix(2) where r.status == 200 {
            if let text = r.text, Sniff.feedKind(text) != nil { return (r.finalURL, statuses) }
        }
        return (alternateLink(in: results[2]), statuses)
    }

    private static func alternateLink(in home: FetchResult) -> URL? {
        guard home.status == 200, let html = home.text else { return nil }
        for tag in html.matches(of: /<link\s[^>]*>/.ignoresCase()).map({ String($0.output) }) {
            guard let rel = HTMLText.attribute("rel", in: tag), rel.lowercased().split(separator: " ").contains("alternate"),
                  let type = HTMLText.attribute("type", in: tag),
                  type.lowercased().contains("rss") || type.lowercased().contains("atom")
                    || type.lowercased().contains("feed+json") || type.lowercased().contains("application/json"),
                  let href = HTMLText.attribute("href", in: tag),
                  let resolved = URL(string: HTMLText.decodeEntities(href), relativeTo: home.finalURL)?.absoluteURL
            else { continue }
            return resolved
        }
        return nil
    }
}
