import Foundation

/// The plain messages the inspector shows instead of tabs.
public enum InspectorMessage {
    public static func notAProfile(_ inputs: [String]) -> String {
        guard let first = inputs.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return "Nothing was shared."
        }
        return "This doesn't look like a Mastodon profile link:\n\(first)"
    }
}

public extension ProfileOutcome {
    /// Nil for `.found`.
    func message(for ref: ProfileRef) -> String? {
        switch self {
        case .found: nil
        case .accountNotFound: "Couldn't find that account on \(ref.home)."
        case .unreachable(let host): "Couldn't reach \(host). Check your connection and try again."
        case .timedOut(let hosts): "Gave up waiting for \(hosts). It may be slow or down; try again later."
        case .noSites: "This profile doesn't link to a website."
        case .nothing(let checked): "No SocialSpec files or feed on \(checked.compactMap { $0.host() }.joined(separator: ", "))."
        }
    }
}
