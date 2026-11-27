import Foundation

/// The only URL schemes a link from someone else's content may open.
public enum SafeURL {
    static let schemes: Set<String> = ["http", "https", "mailto", "tel"]

    public static func allowed(_ url: URL) -> Bool {
        schemes.contains(url.scheme?.lowercased() ?? "")
    }

    /// `url` when its scheme is allowed, otherwise nil.
    public static func filter(_ url: URL?) -> URL? {
        guard let url, allowed(url) else { return nil }
        return url
    }
}
