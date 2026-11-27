import Foundation

/// about.md made safe to render: front matter split off, link and image targets absolute and limited to
/// safe schemes, at most `maxImages` images, no raw HTML, and at most `maxBytes` of Markdown.
public struct AboutDocument: Sendable {
    public let summary: String?
    public let markdown: String
    public let imageURLs: [URL]
    /// The file was longer than `maxBytes` and was cut.
    public let truncated: Bool
}

public extension AboutDocument {
    init(about: String, fileURL: URL, maxImages: Int = 12, maxBytes: Int = 200_000) {
        let fm = FrontMatter.split(about)
        var body = Self.cut(fm.body, maxBytes: maxBytes)
        let truncated = body.utf8.count < fm.body.utf8.count
        body = Self.dropDangerousBlocks(body)
            .replacing(/<(?!https?:|mailto:)[^>\n]+>/.ignoresCase(), with: "")

        var images: [URL] = []
        let inline = /(!?)\[([^\]]*)\]\(((?:[^()\s]|\([^()\s]*\))+)(\s+"[^"]*")?\)/
        body = body.replacing(inline) { m in
            let isImage = !m.output.1.isEmpty
            let text = String(m.output.2)
            guard let url = Self.resolve(String(m.output.3), against: fileURL) else { return text }
            if isImage {
                guard url.scheme == "https" || url.scheme == "http" else { return text }
                if images.count < maxImages {
                    images.append(url)
                    return "![\(text)](\(url.absoluteString))"
                }
                return "[\(text.isEmpty ? "image" : text)](\(url.absoluteString))"
            }
            return "[\(text)](\(url.absoluteString))"
        }
        // Reference-style images would load from anywhere and skip the cap: show them as links.
        body = body.replacing(/!\[([^\]]*)\](?![(])/) { "[\($0.output.1)]" }
        // Reference definitions: resolve, and drop any whose scheme isn't safe.
        body = body.replacing(/^( {0,3}\[[^\]]+\]:)[ \t]*(\S+)(.*)$/.anchorsMatchLineEndings()) { m in
            guard let url = Self.resolve(String(m.output.2), against: fileURL) else { return "" }
            return "\(m.output.1) \(url.absoluteString)\(m.output.3)"
        }
        let summary = fm.meta["summary"].flatMap { $0.isEmpty ? nil : $0 }
        self.init(summary: summary, markdown: body.trimmingCharacters(in: .whitespacesAndNewlines),
                  imageURLs: images, truncated: truncated)
    }

    private static func resolve(_ target: String, against base: URL) -> URL? {
        let cleaned = target.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
        return SafeURL.filter(URL(string: cleaned, relativeTo: base)?.absoluteURL)
    }

    /// At most `maxBytes` of UTF-8, cut back to the last line break.
    private static func cut(_ text: String, maxBytes: Int) -> String {
        guard text.utf8.count > maxBytes else { return text }
        let head = String(decoding: text.utf8.prefix(maxBytes), as: UTF8.self)
        guard let lastBreak = head.lastIndex(of: "\n") else { return String(head.dropLast()) }
        return String(head[..<lastBreak])
    }

    static let dangerousTags = ["script", "style", "iframe", "object", "embed", "form", "template", "textarea"]

    /// Removes `<script>…</script>` and the like in one forward pass; an unclosed one drops the rest of the text.
    static func dropDangerousBlocks(_ text: String) -> String {
        var out = ""
        var i = text.startIndex
        while let open = text.range(of: "<", range: i..<text.endIndex) {
            out += text[i..<open.lowerBound]
            let after = text[open.upperBound...]
            let head = after.prefix(12).lowercased()
            if let tag = dangerousTags.first(where: { head.hasPrefix($0) && !(head.dropFirst($0.count).first?.isLetter ?? false) }) {
                guard let close = text.range(of: "</\(tag)", options: .caseInsensitive, range: open.upperBound..<text.endIndex) else {
                    return out
                }
                let end = text.range(of: ">", range: close.upperBound..<text.endIndex)?.upperBound ?? text.endIndex
                i = end
            } else {
                out += "<"
                i = open.upperBound
            }
        }
        out += text[i...]
        return out
    }
}

/// Everything a site's tabs show, parsed once, off the main thread.
public struct ParsedSite: Sendable {
    public let about: AboutDocument?
    public let following: OPMLDocument?
    public let contact: ContactCard?

    public init(_ site: SiteProbe) {
        about = site.about.map { AboutDocument(about: $0, fileURL: site.aboutURL ?? site.origin) }
        following = site.following.flatMap(OPML.parse)
        contact = site.contact.map(ContactCard.init(vcard:))
    }
}
