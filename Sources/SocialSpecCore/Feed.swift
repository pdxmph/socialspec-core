import Foundation

public struct FeedItem: Sendable, Identifiable {
    public let id = UUID()
    /// Nil when the feed gave none, or when it was only the opening words of the summary (microblog posts).
    public let title: String?
    public let url: URL?
    public let date: Date?
    /// Plain text, at most 280 characters.
    public let summary: String?
}

public struct Feed: Sendable {
    public let title: String?
    public let home: URL?
    public let items: [FeedItem]
}

public enum FeedParser {
    public static func parse(_ text: String, baseURL: URL, maxItems: Int = 15) -> Feed? {
        switch Sniff.feedKind(text) {
        case .json: return parseJSON(text, baseURL: baseURL, maxItems: maxItems)
        case .xml: return parseXML(text, baseURL: baseURL, maxItems: maxItems)
        case nil: return nil
        }
    }

    struct Raw {
        var title: String?
        var url: String?
        var date: String?
        var summaryHTML: String?
    }

    static func finish(_ raw: [Raw], title: String?, home: String?, baseURL: URL, maxItems: Int) -> Feed {
        func abs(_ s: String?) -> URL? {
            guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
            return SafeURL.filter(URL(string: s, relativeTo: baseURL)?.absoluteURL)
        }
        let items = raw.prefix(maxItems).map { r -> FeedItem in
            let summary = r.summaryHTML.map { HTMLText.plain($0) }.flatMap { $0.isEmpty ? nil : $0 }
            var title = r.title.map { HTMLText.decodeEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            if let t = title, t.isEmpty { title = nil }
            if let t = title, let summary {
                let stem = t.replacing(/(…|\.\.\.)\s*$/, with: "").trimmingCharacters(in: .whitespaces)
                if !stem.isEmpty, summary.hasPrefix(stem) { title = nil }
            }
            return FeedItem(title: title, url: abs(r.url), date: r.date.flatMap(parseDate), summary: summary)
        }
        return Feed(title: title?.trimmingCharacters(in: .whitespacesAndNewlines), home: abs(home), items: Array(items))
    }

    static func parseDate(_ s: String) -> Date? {
        let text = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let d = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) { return d }
        if let d = try? Date.ISO8601FormatStyle().parse(text) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z"] {
            f.dateFormat = format
            if let d = f.date(from: text) { return d }
        }
        return nil
    }

    // MARK: JSON Feed

    private struct JSONFeed: Decodable {
        let title: String?
        let homePageUrl: String?
        let items: [Item]?
        struct Item: Decodable {
            let url: String?
            let externalUrl: String?
            let title: String?
            let datePublished: String?
            let dateModified: String?
            let summary: String?
            let contentText: String?
            let contentHtml: String?
        }
    }

    private static func parseJSON(_ text: String, baseURL: URL, maxItems: Int) -> Feed? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let j = try? decoder.decode(JSONFeed.self, from: Data(text.utf8)) else { return nil }
        let raw = (j.items ?? []).map {
            Raw(title: $0.title, url: $0.url ?? $0.externalUrl, date: $0.datePublished ?? $0.dateModified,
                summaryHTML: $0.summary ?? $0.contentText ?? $0.contentHtml)
        }
        return finish(raw, title: j.title, home: j.homePageUrl, baseURL: baseURL, maxItems: maxItems)
    }

    // MARK: RSS, Atom, RDF

    private static func parseXML(_ text: String, baseURL: URL, maxItems: Int) -> Feed? {
        let parser = XMLParser(data: Data(text.utf8))
        parser.shouldProcessNamespaces = true
        let d = XMLFeedDelegate()
        parser.delegate = d
        guard parser.parse() else { return nil }
        let raw = d.entries.map { e in
            Raw(title: e.title, url: d.isAtom ? pickAtomLink(e.links) : (e.link ?? e.guid), date: e.published ?? e.updated ?? e.dcDate,
                summaryHTML: e.summary ?? e.content)
        }
        let home = d.isAtom ? pickAtomLink(d.feedLinks) : d.channelLink
        return finish(raw, title: d.feedTitle, home: home, baseURL: baseURL, maxItems: maxItems)
    }

    private static func pickAtomLink(_ links: [(rel: String?, href: String)]) -> String? {
        links.first { $0.rel == "alternate" }?.href ?? links.first { $0.rel == nil }?.href ?? links.first?.href
    }

    private final class XMLFeedDelegate: NSObject, XMLParserDelegate {
        struct Entry {
            var title, link, guid, published, updated, dcDate, summary, content: String?
            var links: [(rel: String?, href: String)] = []
        }
        var isAtom = false
        var feedTitle: String?
        var channelLink: String?
        var feedLinks: [(rel: String?, href: String)] = []
        var entries: [Entry] = []

        private var current: Entry?
        private var path: [String] = []
        private var buffer = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String] = [:]) {
            if path.isEmpty, name == "feed" { isAtom = true }
            path.append(name)
            buffer = ""
            if name == "item" || name == "entry" { current = Entry() }
            if isAtom, name == "link", let href = attributes["href"] {
                let link = (rel: attributes["rel"], href: href)
                if current != nil { current!.links.append(link) } else if path.count == 2 { feedLinks.append(link) }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { buffer += string }
        func parser(_ parser: XMLParser, foundCDATA data: Data) { buffer += String(data: data, encoding: .utf8) ?? "" }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let text = buffer
            buffer = ""
            defer { path.removeLast() }
            if name == "item" || name == "entry" {
                if let current { entries.append(current) }
                current = nil
                return
            }
            if current != nil {
                // Only direct children of the item or entry.
                guard path.count >= 2, ["item", "entry"].contains(path[path.count - 2]) else { return }
                switch (name, namespaceURI ?? "") {
                case ("title", _): current!.title = text
                case ("link", _) where !isAtom: current!.link = text
                case ("guid", _): current!.guid = text
                case ("pubDate", _), ("published", _): current!.published = text
                case ("updated", _): current!.updated = text
                case ("date", _): current!.dcDate = text
                case ("description", _), ("summary", _): current!.summary = text
                case ("encoded", _), ("content", _): current!.content = text
                default: break
                }
                return
            }
            let parent = path.count >= 2 ? path[path.count - 2] : ""
            if name == "title", ["channel", "feed"].contains(parent), feedTitle == nil { feedTitle = text }
            if name == "link", parent == "channel", !isAtom, channelLink == nil { channelLink = text }
        }
    }
}
