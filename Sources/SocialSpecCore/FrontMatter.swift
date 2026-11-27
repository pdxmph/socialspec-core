import Foundation

/// about.md's optional YAML-ish front matter: flat `key: value` lines between `---` fences.
public struct FrontMatter: Sendable {
    public let meta: [String: String]
    public let body: String

    public static func split(_ md: String) -> FrontMatter {
        let text = md.hasPrefix("\u{FEFF}") ? String(md.dropFirst()) : md
        let lines = text.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else {
            return FrontMatter(meta: [:], body: md)
        }
        var meta: [String: String] = [:]
        for line in lines[1..<end] {
            guard let m = line.wholeMatch(of: /([\w-]+):\s*(.*)/) else { continue }
            var value = String(m.2).trimmingCharacters(in: .whitespaces)
            if value.count >= 2, value.first == "\"", value.last == "\"" {
                value = (try? JSONDecoder().decode(String.self, from: Data(value.utf8))) ?? String(value.dropFirst().dropLast())
            } else if value.count >= 2, value.first == "'", value.last == "'" {
                value = String(value.dropFirst().dropLast())
            }
            meta[String(m.1)] = value
        }
        return FrontMatter(meta: meta, body: lines[(end + 1)...].joined(separator: "\n"))
    }
}
