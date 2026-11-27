import Foundation

public enum FeedKind: Sendable { case xml, json }

/// Checks a response really is the file it claims to be: plenty of sites answer every path with a 200 HTML page.
enum Sniff {
    static func looksHTML(_ r: FetchResult) -> Bool {
        r.contentType.contains("html") || (r.text ?? "").drop(while: \.isWhitespace).hasPrefix("<")
    }

    static func isOPML(_ text: String) -> Bool { xmlRoot(text) == "opml" }

    static func isVCard(_ text: String) -> Bool {
        text.drop(while: { $0.isWhitespace || $0 == "\u{FEFF}" }).uppercased().hasPrefix("BEGIN:VCARD")
    }

    static func feedKind(_ text: String) -> FeedKind? {
        let t = text.drop(while: { $0.isWhitespace || $0 == "\u{FEFF}" })
        if t.hasPrefix("{") {
            struct Version: Decodable { let version: String? }
            let v = try? JSONDecoder().decode(Version.self, from: Data(t.utf8))
            return (v?.version ?? "").contains("jsonfeed") ? .json : nil
        }
        guard t.hasPrefix("<") else { return nil }
        return ["rss", "feed", "RDF"].contains(xmlRoot(String(t)) ?? "") ? .xml : nil
    }

    /// The root element's local name, or nil when the text isn't well-formed XML.
    static func xmlRoot(_ text: String) -> String? {
        let parser = XMLParser(data: Data(text.utf8))
        parser.shouldProcessNamespaces = true
        let delegate = RootCatcher()
        parser.delegate = delegate
        return parser.parse() ? delegate.root : nil
    }

    private final class RootCatcher: NSObject, XMLParserDelegate {
        var root: String?
        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes: [String: String] = [:]) {
            if root == nil { root = elementName }
        }
    }
}
