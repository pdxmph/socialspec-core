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
        return handleInText(trimmed)
    }

    /// `@user@server` inside a sentence. The leading `@` is required here, so an email address isn't taken for a handle.
    private static func handleInText(_ text: String) -> ProfileRef? {
        let pattern = /(?:^|[\s(])@([A-Za-z0-9_.\-]+)@([A-Za-z0-9.\-]+\.[A-Za-z]{2,})(?=$|[\s),!?;:]|\.(?:\s|$))/
        guard let m = text.firstMatch(of: pattern) else { return nil }
        return ProfileRef(user: String(m.1), home: String(m.2), viewedOn: nil)
    }

    private static func parseHandle(_ text: String) -> ProfileRef? {
        let handlePattern = /^@?([A-Za-z0-9_.\-]+)@([A-Za-z0-9.\-]+\.[A-Za-z]{2,})$/
        guard let m = text.wholeMatch(of: handlePattern) else { return nil }
        return ProfileRef(user: String(m.1), home: String(m.2), viewedOn: nil)
    }

    /// Every http(s) URL in the text, including ones carried in the query of another app's link
    /// (`ivory://open?url=https%3A%2F%2F…`).
    private static func urls(in text: String) -> [URL] {
        var found: [URL] = []
        if let whole = URL(string: text), whole.scheme != nil { found.append(whole) }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            found += detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
        }
        return found.flatMap { url -> [URL] in
            if url.scheme == "https" || url.scheme == "http" { return [url] }
            let values = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.compactMap(\.value) ?? []
            return values.compactMap(URL.init(string:)).filter { $0.scheme == "https" || $0.scheme == "http" }
        }
    }

    private static func parse(url: URL) -> ProfileRef? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        let parts = url.path().split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
        guard let first = parts.first else { return nil }

        if first.hasPrefix("@") {
            // A post (/@user/<digits>) or any page under a profile: its author.
            let name = first.dropFirst()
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
        // /users/<user>, and a post's ActivityPub id, /users/<user>/statuses/<digits>.
        if first == "users", parts.count == 2 || (parts.count == 4 && parts[2] == "statuses"), !parts[1].isEmpty {
            return ProfileRef(user: parts[1], home: host, viewedOn: nil)
        }
        return nil
    }
}
