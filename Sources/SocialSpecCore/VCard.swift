import Foundation

public struct VCardProperty: Sendable {
    /// Uppercased, without any `item1.` group prefix.
    public let name: String
    /// Parameter names uppercased; values unquoted.
    public let params: [String: String]
    /// The value exactly as written.
    public let raw: String
    /// The value with `\n`, `\,`, `\;` and `\\` unescaped.
    public let value: String
}

public enum VCard {
    public static func parse(_ text: String) -> [VCardProperty] {
        let unfolded = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacing(/\n[ \t]/, with: "")
        return unfolded.split(separator: "\n").compactMap { line in
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let head = line[..<colon].split(separator: ";")
            guard let nameGroup = head.first else { return nil }
            var params: [String: String] = [:]
            for p in head.dropFirst() {
                let kv = p.split(separator: "=", maxSplits: 1)
                let value = kv.count > 1 ? String(kv[1]).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) : ""
                params[String(kv[0]).uppercased()] = value
            }
            let raw = String(line[line.index(after: colon)...])
            return VCardProperty(name: String(nameGroup.split(separator: ".").last ?? nameGroup).uppercased(),
                                 params: params, raw: raw, value: unescape(raw))
        }
    }

    static func unescape(_ v: String) -> String {
        v.replacing(/\\[nN]/, with: "\n").replacing(/\\([,;\\])/) { String($0.output.1) }
    }
}

public struct ContactRow: Sendable, Identifiable {
    public let id = UUID()
    public let label: String
    public let value: String
    public let link: URL?
}

/// contact.vcf as the rows the Contact tab shows, in the userscript's order.
public struct ContactCard: Sendable {
    public var name: String?
    public var rows: [ContactRow]
}

public extension ContactCard {
    init(vcard: String) {
        let props = VCard.parse(vcard)
        func all(_ names: String...) -> [VCardProperty] { props.filter { names.contains($0.name) } }
        var rows: [ContactRow] = []
        func row(_ label: String, _ value: String, _ link: URL? = nil) { rows.append(ContactRow(label: label, value: value, link: link)) }

        let fn = all("FN").first?.value
        if let fn { row("Name", fn) }
        for p in all("ORG", "TITLE") {
            row(p.name == "ORG" ? "Organization" : "Title", p.value.replacingOccurrences(of: ";", with: ", "))
        }
        for p in all("EMAIL") {
            let preferred = p.params["PREF"] != nil || (p.params["TYPE"] ?? "").lowercased().contains("pref")
            row(preferred ? "Email · preferred" : "Email", p.value, SafeURL.filter(URL(string: "mailto:\(p.value)")))
        }
        for p in all("TEL") {
            let number = p.value.hasPrefix("tel:") ? String(p.value.dropFirst(4)) : p.value
            row("Phone", number, URL(string: "tel:\(number.filter { !$0.isWhitespace })"))
        }
        for p in all("URL") {
            let url = SafeURL.filter(URL(string: p.value))
            row("Website", url?.host()?.replacing(/^www\./, with: "") ?? p.value, url)
        }
        var seen = Set<String>()
        for p in all("SOCIALPROFILE", "X-SOCIALPROFILE", "IMPP") where seen.insert(p.value).inserted {
            let type = p.params["TYPE"].map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() } ?? "Profile"
            let isWeb = p.value.hasPrefix("http://") || p.value.hasPrefix("https://")
            row(type, isWeb ? p.value.replacing(/^https?:\/\//, with: "") : p.value, isWeb ? URL(string: p.value) : nil)
        }
        for p in all("ADR") {
            let parts = p.raw.split(separator: ";", omittingEmptySubsequences: false).dropFirst(2)
                .map { VCard.unescape(String($0)) }.filter { !$0.isEmpty }
            if !parts.isEmpty { row("Address", parts.joined(separator: ", ")) }
        }
        for p in all("NOTE") { row("Note", p.value) }
        self.init(name: fn, rows: rows)
    }
}
