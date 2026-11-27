import Foundation

/// How sure we are that the site is this person's.
public enum Trust: Equatable, Sendable {
    /// The account's server confirmed a rel=me link back from the site.
    case verified(by: String)
    /// The site's contact.vcf names this account.
    case backlink
    case unverified

    public var line: String {
        switch self {
        case .verified(let host): "verified by \(host)"
        case .backlink: "site links back to this account"
        case .unverified: "linked from profile, not verified"
        }
    }

    public var isTrusted: Bool { self != .unverified }
}

public struct SocialProfile: Sendable {
    public let account: Account
    public let site: SiteProbe
    public let trust: Trust
}

public enum ProfileOutcome: Sendable {
    case found(SocialProfile)
    /// The profile links to sites, but none has SocialSpec files or a feed.
    case nothing(checked: [URL])
    /// The profile doesn't link to any site root.
    case noSites
    case accountNotFound
}

/// Keeps each site's probe for `ttl` seconds, in memory.
public actor ProbeCache {
    private let ttl: TimeInterval
    private let now: @Sendable () -> Date
    private var entries: [URL: (at: Date, probe: SiteProbe)] = [:]

    public init(ttl: TimeInterval = 6 * 3600, now: @escaping @Sendable () -> Date = Date.init) {
        self.ttl = ttl
        self.now = now
    }

    public func probe(_ origin: URL, using fetcher: Fetching) async -> SiteProbe {
        if let hit = entries[origin], now().timeIntervalSince(hit.at) < ttl { return hit.probe }
        let probe = await Prober.probe(origin, using: fetcher)
        entries[origin] = (now(), probe)
        return probe
    }
}

public struct ProfileLoader: Sendable {
    public let fetcher: Fetching
    let cache: ProbeCache

    public init(fetcher: Fetching, cache: ProbeCache) {
        self.fetcher = fetcher
        self.cache = cache
    }

    public func load(_ ref: ProfileRef) async -> ProfileOutcome {
        guard let lookup = await AccountLookup.lookup(ref, using: fetcher) else { return .accountNotFound }
        let candidates = SiteCandidates.from(lookup.account)
        guard !candidates.isEmpty else { return .noSites }

        let probes = await withTaskGroup(of: (Int, SiteProbe).self) { group in
            for (i, c) in candidates.enumerated() {
                group.addTask { (i, await cache.probe(c.origin, using: fetcher)) }
            }
            var out = [SiteProbe?](repeating: nil, count: candidates.count)
            for await (i, p) in group { out[i] = p }
            return out.compactMap { $0 }
        }
        let pick = probes.firstIndex(where: \.hasWellKnown) ?? probes.firstIndex { $0.feedURL != nil }
        guard let pick else { return .nothing(checked: candidates.map(\.origin)) }

        let site = probes[pick]
        let trust: Trust
        if candidates[pick].verified {
            trust = .verified(by: lookup.checkedBy)
        } else if let contact = site.contact?.lowercased(),
                  [lookup.account.url, "@\(ref.acct)"].contains(where: { contact.contains($0.lowercased()) }) {
            trust = .backlink
        } else {
            trust = .unverified
        }
        return .found(SocialProfile(account: lookup.account, site: site, trust: trust))
    }
}
