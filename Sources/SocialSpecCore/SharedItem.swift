import Foundation

/// Turns one loaded share-sheet item into text. Apps hand links over as a URL, an NSURL, a string,
/// attributed text, or (often on the Mac) the URL's raw bytes.
public enum SharedItem {
    public static func text(from item: Any) -> String? {
        let raw: String? = switch item {
        case let url as URL: url.absoluteString
        case let string as String: string
        case let attributed as NSAttributedString: attributed.string
        case let data as Data: String(data: data, encoding: .utf8)
            ?? URL(dataRepresentation: data, relativeTo: nil).flatMap { $0.scheme == nil ? nil : $0.absoluteString }
        default: nil
        }
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)),
              !text.isEmpty else { return nil }
        return text
    }
}
