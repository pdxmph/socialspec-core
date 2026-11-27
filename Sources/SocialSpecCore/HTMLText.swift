import Foundation

/// Small, dependency-free HTML helpers for the HTML Mastodon and feeds emit. Not a general HTML parser.
public enum HTMLText {
    /// `href`s of `<a>` tags, skipping any whose class list contains one of `skippingClasses`.
    static func links(in html: String, skippingClasses: [String] = []) -> [String] {
        let tagPattern = /<a\s[^>]*>/.ignoresCase()
        return html.matches(of: tagPattern).compactMap { match -> String? in
            let tag = String(match.output)
            guard let href = attribute("href", in: tag) else { return nil }
            let classes = (attribute("class", in: tag) ?? "").split(separator: " ").map(String.init)
            if classes.contains(where: skippingClasses.contains) { return nil }
            return decodeEntities(href)
        }
    }

    /// The value of attribute `name` in one tag's text, or nil.
    static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = try! Regex(#"\s\#(name)\s*=\s*("([^"]*)"|'([^']*)')"#).ignoresCase()
        guard let m = tag.firstMatch(of: pattern) else { return nil }
        return (m.output[2].substring ?? m.output[3].substring).map(String.init)
    }

    /// The text of some HTML: tags stripped, entities decoded, whitespace collapsed, cut to `max` characters.
    public static func plain(_ html: String, max: Int = 280) -> String {
        let noTags = html.replacing(/<[^>]*>/, with: " ")
        let text = decodeEntities(noTags).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard text.count > max else { return text }
        return String(text.prefix(max - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
                     "mdash": "—", "ndash": "–", "hellip": "…", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“"]
        return text.replacing(/&(#[xX][0-9A-Fa-f]+|#[0-9]+|[A-Za-z]+);/) { match in
            let body = String(match.output.1)
            if body.hasPrefix("#x") || body.hasPrefix("#X") {
                return UInt32(body.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.output.0)
            }
            if body.hasPrefix("#") {
                return UInt32(body.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.output.0)
            }
            return named[body] ?? String(match.output.0)
        }
    }
}
