import Foundation

public struct OPMLEntry: Sendable, Identifiable {
    public let id = UUID()
    public let name: String
    public let site: URL?
    public let feed: URL?
}

public struct OPMLGroup: Sendable, Identifiable {
    public let id = UUID()
    /// The folder's title; nil for entries at the top level.
    public let heading: String?
    public let entries: [OPMLEntry]

    public init(heading: String?, entries: [OPMLEntry]) {
        self.heading = heading
        self.entries = entries
    }
}

public struct OPMLDocument: Sendable {
    public let title: String?
    public let groups: [OPMLGroup]
    public var count: Int { groups.reduce(0) { $0 + $1.entries.count } }
}

public enum OPML {
    public static func parse(_ text: String) -> OPMLDocument? {
        let parser = XMLParser(data: Data(text.utf8))
        let builder = Builder()
        parser.delegate = builder
        guard parser.parse(), builder.root == "opml" else { return nil }
        var groups: [OPMLGroup] = []
        walk(builder.body.children, heading: nil, into: &groups)
        return OPMLDocument(title: builder.title?.trimmingCharacters(in: .whitespacesAndNewlines), groups: groups)
    }

    private static func walk(_ outlines: [Outline], heading: String?, into groups: inout [OPMLGroup]) {
        let isLeaf: (Outline) -> Bool = { $0.attrs["xmlUrl"] != nil || $0.attrs["url"] != nil || $0.attrs["htmlUrl"] != nil }
        let leaves = outlines.filter(isLeaf)
        if !leaves.isEmpty { groups.append(OPMLGroup(heading: heading, entries: leaves.map(entry))) }
        for folder in outlines where !isLeaf(folder) {
            walk(folder.children, heading: nonEmpty(folder.attrs["title"]) ?? nonEmpty(folder.attrs["text"]), into: &groups)
        }
    }

    private static func entry(_ o: Outline) -> OPMLEntry {
        let feed = SafeURL.filter(o.attrs["xmlUrl"].flatMap(URL.init(string:)))
        let site = SafeURL.filter((o.attrs["htmlUrl"] ?? o.attrs["url"]).flatMap(URL.init(string:)))
            ?? feed.flatMap { f in
                var c = URLComponents()
                c.scheme = f.scheme
                c.host = f.host()
                c.port = f.port
                return c.url
            }
        let host = (site ?? feed)?.host()?.replacing(/^www\./, with: "") ?? "Untitled"
        return OPMLEntry(name: nonEmpty(o.attrs["title"]) ?? nonEmpty(o.attrs["text"]) ?? host, site: site, feed: feed)
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    final class Outline {
        let attrs: [String: String]
        var children: [Outline] = []
        init(_ attrs: [String: String]) { self.attrs = attrs }
    }

    private final class Builder: NSObject, XMLParserDelegate {
        var root: String?
        var title: String?
        let body = Outline([:])
        private var stack: [Outline] = []
        private var inTitle = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String] = [:]) {
            if root == nil { root = name }
            switch name {
            case "title": inTitle = stack.isEmpty
            case "body": stack = [body]
            case "outline" where !stack.isEmpty:
                let o = Outline(attributes)
                stack.last!.children.append(o)
                stack.append(o)
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "title" { inTitle = false }
            if name == "outline", stack.count > 1 { stack.removeLast() }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inTitle { title = (title ?? "") + string }
        }
    }
}
