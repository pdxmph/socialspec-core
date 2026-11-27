import Foundation

/// A Mastodon account to look up: `user` on the person's own server (`home`),
/// and the server the link was viewed through when that is a different one.
public struct ProfileRef: Equatable, Sendable {
    public let user: String
    public let home: String
    public let viewedOn: String?

    public init(user: String, home: String, viewedOn: String?) {
        self.user = user
        self.home = home.lowercased()
        let viewed = viewedOn?.lowercased()
        self.viewedOn = viewed == self.home ? nil : viewed
    }

    /// `user@home`, the form a server other than `home` needs for a lookup.
    public var acct: String { "\(user)@\(home)" }
}

/// Turns a shared link, a handle, or text containing either into a `ProfileRef`.
public enum ProfileLink {
    public static func parse(_ inputs: [String]) -> ProfileRef? {
        for input in inputs {
            if let ref = parse(input) { return ref }
        }
        return nil
    }

    public static func parse(_ input: String) -> ProfileRef? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let handle = parseHandle(trimmed) { return handle }
        for url in urls(in: trimmed) {
            if let ref = parse(url: url) { return ref }
        }
        return nil
    }

    private static func parseHandle(_ text: String) -> ProfileRef? {
        let handlePattern = /^@?([A-Za-z0-9_.\-]+)@([A-Za-z0-9.\-]+\.[A-Za-z]{2,})$/
        guard let m = text.wholeMatch(of: handlePattern) else { return nil }
        return ProfileRef(user: String(m.1), home: String(m.2), viewedOn: nil)
    }

    private static func urls(in text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range).compactMap(\.url)
            .filter { $0.scheme == "https" || $0.scheme == "http" }
    }

    private static func parse(url: URL) -> ProfileRef? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        let parts = url.path().split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
        guard let first = parts.first else { return nil }

        if first.hasPrefix("@") {
            let name = first.dropFirst()
            // A status: /@user/<digits>.
            if parts.count > 1, parts[1].allSatisfy(\.isNumber) { return nil }
            let pieces = name.split(separator: "@", omittingEmptySubsequences: false)
            switch pieces.count {
            case 1 where !pieces[0].isEmpty:
                return ProfileRef(user: String(pieces[0]), home: host, viewedOn: nil)
            case 2 where !pieces[0].isEmpty && !pieces[1].isEmpty:
                return ProfileRef(user: String(pieces[0]), home: String(pieces[1]), viewedOn: host)
            default:
                return nil
            }
        }
        if first == "users", parts.count == 2, !parts[1].isEmpty {
            return ProfileRef(user: parts[1], home: host, viewedOn: nil)
        }
        return nil
    }
}
