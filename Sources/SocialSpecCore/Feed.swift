import Foundation
import CryptoKit

public struct FeedItem: Sendable, Identifiable {
    /// Stable across parses of the same feed text: the feed's own id, else the item's URL, else a hash of title and date.
    /// Scoped to its feed: key caches by (feed URL, id), not by id alone. Uniqueness within one feed is not guaranteed
    /// (a feed may repeat an id), so dedupe before using items as SwiftUI `ForEach` identities.
    public let id: String
    /// Nil when the feed gave none, or when it was only the opening words of the summary (microblog posts).
    public let title: String?
    public let url: URL?
    public let date: Date?
    /// Plain text, at most 280 characters.
    public let summary: String?
    /// The item's full HTML (RSS `content:encoded` else `description`; Atom `content` else `summary`;
    /// JSON `content_html` else `content_text` as paragraphs). Untrusted markup.
    public let contentHTML: String?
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
        var id: String?
        var contentHTML: String?
    }

    static func paragraphs(_ text: String) -> String? {
        let blocks = text.replacing(/\r\n?/, with: "\n").components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if blocks.isEmpty { return nil }
        return blocks.map { b in
            let e = b.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
            return "<p>" + e.replacing("\n", with: "<br>") + "</p>"
        }.joined()
    }

    static func sha256Hex(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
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
            let url = abs(r.url)
            let explicit = r.id?.trimmingCharacters(in: .whitespacesAndNewlines)
            let id = explicit.flatMap { $0.isEmpty ? nil : $0 } ?? url?.absoluteString
                ?? "sha256:" + sha256Hex((r.title ?? "") + "\n" + (r.date ?? ""))
            let html = r.contentHTML.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            return FeedItem(id: id, title: title, url: url, date: r.date.flatMap(parseDate), summary: summary, contentHTML: html)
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
        /// Accepts a string, integer or double; anything else becomes nil.
        struct LenientID: Decodable {
            let value: String?
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let s = try? c.decode(String.self) { value = s }
                else if let i = try? c.decode(Int64.self) { value = String(i) }
                else if let d = try? c.decode(Double.self) { value = String(d) }
                else { value = nil }
            }
        }
        struct Item: Decodable {
            let id: LenientID?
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
                summaryHTML: $0.summary ?? $0.contentText ?? $0.contentHtml,
                id: $0.id?.value, contentHTML: $0.contentHtml ?? $0.contentText.flatMap(paragraphs))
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
                summaryHTML: e.summary ?? e.content,
                id: e.guid, contentHTML: contentHTML(e))
        }
        let home = d.isAtom ? pickAtomLink(d.feedLinks) : d.channelLink
        return finish(raw, title: d.feedTitle, home: home, baseURL: baseURL, maxItems: maxItems)
    }

    /// The item's full HTML. Atom text content (type "text", or no type) is escaped into paragraphs; html and xhtml pass through.
    private static func contentHTML(_ e: XMLFeedDelegate.Entry) -> String? {
        if let c = e.content { return e.contentIsText ? paragraphs(c) : c }
        if let s = e.summary { return e.summaryIsText ? paragraphs(s) : s }
        return nil
    }

    private static func pickAtomLink(_ links: [(rel: String?, href: String)]) -> String? {
        links.first { $0.rel == "alternate" }?.href ?? links.first { $0.rel == nil }?.href ?? links.first?.href
    }

    private final class XMLFeedDelegate: NSObject, XMLParserDelegate {
        struct Entry {
            var title, link, guid, published, updated, dcDate, summary, content: String?
            var summaryIsText = false, contentIsText = false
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
        private var xhtml: (depth: Int, field: String, html: String, wrapper: Int)?  // wrapper: 0 none yet, 1 open, 2 closed
        private var pendingType: String?
        static let atomNamespace = "http://www.w3.org/2005/Atom"
        static let contentNamespace = "http://purl.org/rss/1.0/modules/content/"
        static let rss1Namespace = "http://purl.org/rss/1.0/"
        static let voidElements: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"]

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String] = [:]) {
            if path.isEmpty, name == "feed" { isAtom = true }
            if xhtml != nil {
                path.append(name)
                // The wrapping div, when it is the first thing in the content: skipped, with its end tag.
                if path.count == xhtml!.depth + 1, xhtml!.wrapper == 0, name == "div",
                   xhtml!.html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    xhtml!.wrapper = 1
                    return
                }
                let attrs = attributes.sorted { $0.key < $1.key }
                    .map { " \($0.key)=\"\(Self.escape($0.value))\"" }.joined()
                xhtml!.html += "<\(name)\(attrs)>"
                return
            }
            path.append(name)
            if current != nil, name == "content" || name == "summary", attributes["type"] == "xhtml", path.count >= 2, path[path.count - 2] == "entry" {
                xhtml = (path.count, name, "", 0)
                return
            }
            if current != nil, name == "content" || name == "summary", path.count >= 2, path[path.count - 2] == "entry" {
                pendingType = attributes["type"]
            }
            buffer = ""
            if name == "item" || name == "entry" { current = Entry() }
            if isAtom, name == "link", let href = attributes["href"] {
                let link = (rel: attributes["rel"], href: href)
                if current != nil { current!.links.append(link) } else if path.count == 2 { feedLinks.append(link) }
            }
        }

        /// Sets `field` unless `value` is blank and the field already holds something. Returns whether it was set.
        @discardableResult
        static func fill(_ field: inout String?, _ value: String) -> Bool {
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, field != nil { return false }
            field = value
            return true
        }

        static func escape(_ s: String) -> String {
            s.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;")
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if xhtml != nil { xhtml!.html += Self.escape(string) } else { buffer += string }
        }
        func parser(_ parser: XMLParser, foundCDATA data: Data) {
            let t = String(data: data, encoding: .utf8) ?? ""
            if xhtml != nil { xhtml!.html += Self.escape(t) } else { buffer += t }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let text = buffer
            buffer = ""
            defer { path.removeLast() }
            if let x = xhtml {
                if path.count > x.depth {
                    let isWrapper = x.wrapper == 1 && path.count == x.depth + 1 && name == "div"
                    if isWrapper { xhtml!.wrapper = 2 }
                    if !isWrapper, !Self.voidElements.contains(name.lowercased()) { xhtml!.html += "</\(name)>" }
                } else {
                    let html = x.html.trimmingCharacters(in: .whitespacesAndNewlines)
                    if x.field == "summary" { current?.summary = html } else { current?.content = html }
                    xhtml = nil
                }
                return
            }
            if name == "item" || name == "entry" {
                if let current { entries.append(current) }
                current = nil
                return
            }
            if current != nil {
                // Only direct children of the item or entry.
                guard path.count >= 2, ["item", "entry"].contains(path[path.count - 2]) else { return }
                let ns = namespaceURI ?? ""
                // Feed vocabulary only: no namespace, Atom, or RSS 1.0. Media RSS, iTunes and other modules reuse these local names.
                let native = ns.isEmpty || ns == Self.atomNamespace || ns == Self.rss1Namespace
                let isText = isAtom && (pendingType == nil || pendingType == "text" || pendingType == "text/plain")
                switch name {
                case "title" where native: current!.title = text
                case "link" where native && !isAtom: current!.link = text
                case "guid" where native: Self.fill(&current!.guid, text)
                case "id" where native && isAtom: Self.fill(&current!.guid, text)
                case "pubDate" where native, "published" where native: current!.published = text
                case "updated" where native: current!.updated = text
                case "date": current!.dcDate = text
                case "description" where native, "summary" where native:
                    if Self.fill(&current!.summary, text) { current!.summaryIsText = isText }
                case "encoded" where ns == Self.contentNamespace, "content" where native:
                    if Self.fill(&current!.content, text) { current!.contentIsText = name == "content" && isText }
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
