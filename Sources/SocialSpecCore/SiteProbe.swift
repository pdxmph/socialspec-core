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
    /// Pages on this site its homepage points to as the blog (rel=me, or a path like `/blog/`), for a wider feed search.
    public var blogPages: [URL] = []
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
        let (feedURL, blogPages, feedStatuses) = await feed
        probe.feedURL = feedURL
        probe.blogPages = blogPages
        let statuses = [a.status, f.status, c.status] + feedStatuses
        probe.hadNetworkFailure = statuses.contains(0)
        probe.unreachable = statuses.allSatisfy { $0 == 0 }
        return probe
    }

    static func findFeed(base: String, using fetcher: Fetching) async -> URL? {
        await findFeedDetailed(base: base, using: fetcher).url
    }

    /// Paths tried after the homepage's alternate link: WordPress, then the usual static-site names.
    static let otherFeedPaths = ["/feed/", "/rss.xml", "/atom.xml", "/index.xml"]

    /// Tries /feed.xml, /feed.json, the homepage's alternate link and `otherFeedPaths` at the same time,
    /// preferring them in that order. Also returns the homepage's blog links.
    static func findFeedDetailed(base: String, using fetcher: Fetching) async
        -> (url: URL?, blogPages: [URL], statuses: [Int]) {
        let paths = ["/feed.xml", "/feed.json", "/"] + otherFeedPaths
        let results = await withTaskGroup(of: (Int, FetchResult).self) { group in
            for (i, path) in paths.enumerated() {
                group.addTask { (i, await fetcher.get(URL(string: base + path)!)) }
            }
            var out = [FetchResult?](repeating: nil, count: paths.count)
            for await (i, r) in group { out[i] = r }
            return out.map { $0! }
        }
        let statuses = results.map(\.status)
        let home = results[2]
        let blogPages = home.status == 200 ? home.text.map { blogPages(in: $0, base: home.finalURL) } ?? [] : []
        let site = URL(string: base + "/")!
        // A guessed path only counts if it stays on the site: some redirect to another site's feed.
        func feed(_ r: FetchResult) -> URL? {
            guard r.status == 200, SiteCandidates.sameSite(r.finalURL, site),
                  let text = r.text, Sniff.feedKind(text) != nil else { return nil }
            return r.finalURL
        }
        let found = feed(results[0]) ?? feed(results[1]) ?? alternateLink(in: home)
            ?? results.dropFirst(3).lazy.compactMap(feed).first
        return (found, blogPages, statuses)
    }

    /// First path segments that usually mean "the blog".
    static let blogSegments: Set<String> = ["blog", "posts", "writing", "journal", "notes", "articles", "weblog"]

    /// Links on the same site (`www.` or not) that the page marks rel=me or whose path starts like a blog. At most 3.
    static func blogPages(in html: String, base: URL, max: Int = 3) -> [URL] {
        func bare(_ host: String?) -> String? {
            guard let h = host?.lowercased() else { return nil }
            return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
        }
        guard let site = bare(base.host()) else { return [] }
        var found: [URL] = []
        for match in html.matches(of: /<(?:a|link)\s[^>]*>/.ignoresCase()) {
            let tag = String(match.output)
            guard let href = HTMLText.attribute("href", in: tag),
                  let url = URL(string: HTMLText.decodeEntities(href), relativeTo: base)?.absoluteURL,
                  url.scheme == "https" || url.scheme == "http", bare(url.host()) == site else { continue }
            let segments = url.path().split(separator: "/").map { $0.lowercased() }
            guard let first = segments.first else { continue }
            let isMe = (HTMLText.attribute("rel", in: tag) ?? "").lowercased().split(separator: " ").contains("me")
            guard isMe || blogSegments.contains(first) else { continue }
            if !found.contains(url) { found.append(url) }
            if found.count == max { break }
        }
        return found
    }

    static func alternateLink(in home: FetchResult) -> URL? {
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

/// Looks for a feed through pages rather than site roots: the page itself may be a feed, or name one.
public enum FeedSearch {
    /// The first page, in order, that is or names a feed.
    public static func find(_ pages: [PageLink], using fetcher: Fetching) async -> (page: PageLink, feed: URL)? {
        let found = await withTaskGroup(of: (Int, URL?).self) { group in
            for (i, page) in pages.enumerated() {
                group.addTask {
                    let r = await fetcher.get(page.url)
                    guard r.status == 200, let text = r.text else { return (i, nil) }
                    if Sniff.feedKind(text) != nil { return (i, r.finalURL) }
                    return (i, Prober.alternateLink(in: r))
                }
            }
            var out = [URL?](repeating: nil, count: pages.count)
            for await (i, url) in group { out[i] = url }
            return out
        }
        guard let i = found.firstIndex(where: { $0 != nil }), let feed = found[i] else { return nil }
        return (pages[i], feed)
    }
}
