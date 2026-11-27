import Foundation

/// about.md made safe to render: front matter split off, link and image targets absolute,
/// at most `maxImages` images, and no raw HTML.
public struct AboutDocument: Sendable {
    public let summary: String?
    public let markdown: String
    public let imageURLs: [URL]
}

public extension AboutDocument {
    init(about: String, fileURL: URL, maxImages: Int = 12) {
        let fm = FrontMatter.split(about)
        var body = fm.body
            .replacing(/<(script|style|iframe|object|embed|form|template)\b[^>]*>[\s\S]*?<\/\1\s*>/.ignoresCase(), with: "")
            .replacing(/<(?!https?:|mailto:)[^>\n]+>/.ignoresCase(), with: "")

        var images: [URL] = []
        let link = /(!?)\[([^\]]*)\]\(((?:[^()\s]|\([^()\s]*\))+)(\s+"[^"]*")?\)/
        body = body.replacing(link) { m in
            let isImage = !m.output.1.isEmpty
            let text = String(m.output.2)
            let target = String(m.output.3)
            guard let url = Self.resolve(target, against: fileURL) else { return text }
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
        let summary = fm.meta["summary"].flatMap { $0.isEmpty ? nil : $0 }
        self.init(summary: summary, markdown: body.trimmingCharacters(in: .whitespacesAndNewlines), imageURLs: images)
    }

    /// An absolute http(s) or mailto URL, or nil for any other scheme.
    private static func resolve(_ target: String, against base: URL) -> URL? {
        guard let url = URL(string: target, relativeTo: base)?.absoluteURL else { return nil }
        return ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") ? url : nil
    }
}
