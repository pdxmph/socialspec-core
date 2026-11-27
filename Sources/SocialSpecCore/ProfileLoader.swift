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
    /// The account's server, or every linked site, couldn't be reached.
    case unreachable(host: String)
    /// The whole load ran past its time limit while waiting on these servers.
    case timedOut(waitingOn: String)
}

/// What a load is doing, for the line under the spinner.
public enum LoadStep: Equatable, Sendable {
    case lookingUp(host: String)
    case checkingSites(hosts: [String])

    public var line: String {
        switch self {
        case .lookingUp(let host): "Looking up the account on \(host)…"
        case .checkingSites(let hosts): "Checking \(hosts.joined(separator: ", "))…"
        }
    }

    var hosts: String {
        switch self {
        case .lookingUp(let host): host
        case .checkingSites(let hosts): hosts.joined(separator: ", ")
        }
    }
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
        // A probe with a network failure may be missing files; don't remember it.
        if !probe.hadNetworkFailure { entries[origin] = (now(), probe) }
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

    /// Looks the profile up and probes its sites, giving up after `limit`.
    public func load(_ ref: ProfileRef, within limit: Duration = .seconds(25),
                     progress: @escaping @Sendable (LoadStep) -> Void = { _ in }) async -> ProfileOutcome {
        let last = LastStep(.lookingUp(host: ref.home))
        let outcome = await Deadline.run(limit) {
            await run(ref) { step in
                last.set(step)
                progress(step)
            }
        }
        return outcome ?? .timedOut(waitingOn: last.get().hosts)
    }

    private func run(_ ref: ProfileRef, progress: @Sendable (LoadStep) -> Void) async -> ProfileOutcome {
        progress(.lookingUp(host: ref.home))
        let lookup: LookupResult
        switch await AccountLookup.resolve(ref, using: fetcher) {
        case .success(let result): lookup = result
        case .failure(.unreachable): return .unreachable(host: ref.home)
        case .failure(.notFound): return .accountNotFound
        }
        let candidates = SiteCandidates.from(lookup.account)
        let pages = SiteCandidates.pages(from: lookup.account)
        guard !candidates.isEmpty || !pages.isEmpty else { return .noSites }
        if !candidates.isEmpty {
            progress(.checkingSites(hosts: candidates.compactMap { $0.origin.host() }))
        }

        let probes = await withTaskGroup(of: (Int, SiteProbe).self) { group in
            for (i, c) in candidates.enumerated() {
                group.addTask { (i, await cache.probe(c.origin, using: fetcher)) }
            }
            var out = [SiteProbe?](repeating: nil, count: candidates.count)
            for await (i, p) in group { out[i] = p }
            return out.compactMap { $0 }
        }
        let pick = probes.firstIndex(where: \.hasWellKnown) ?? probes.firstIndex { $0.feedURL != nil }
        guard let pick else {
            if let found = await searchFurther(lookup, candidates: candidates, probes: probes, pages: pages, progress: progress) {
                return .found(found)
            }
            if !probes.isEmpty, probes.allSatisfy(\.unreachable), let host = candidates.first?.origin.host() {
                return .unreachable(host: host)
            }
            if candidates.isEmpty { return .noSites }
            return .nothing(checked: candidates.map(\.origin))
        }

        let site = probes[pick]
        let trust: Trust
        if candidates[pick].verified {
            trust = .verified(by: lookup.checkedBy)
        } else if let contact = site.contact, Self.contact(contact, namesAccount: lookup.account, ref: ref) {
            trust = .backlink
        } else {
            trust = .unverified
        }
        return .found(SocialProfile(account: lookup.account, site: site, trust: trust))
    }

    /// No site root had SocialSpec files or a feed: look for a feed through the homepages' blog links and
    /// the profile's links to pages.
    private func searchFurther(_ lookup: LookupResult, candidates: [SiteCandidate], probes: [SiteProbe],
                               pages: [PageLink], progress: @Sendable (LoadStep) -> Void) async -> SocialProfile? {
        var links: [PageLink] = []
        for (c, probe) in zip(candidates, probes) {
            links += probe.blogPages.map { PageLink(url: $0, verified: c.verified) }
        }
        links += pages
        links = Array((links.filter(\.verified) + links.filter { !$0.verified }).prefix(6))
        guard !links.isEmpty else { return nil }
        var hosts: [String] = []
        for host in links.compactMap({ $0.url.host() }) where !hosts.contains(host) { hosts.append(host) }
        progress(.checkingSites(hosts: hosts))
        guard let (page, feed) = await FeedSearch.find(links, using: fetcher),
              let origin = SiteCandidates.origin(of: page.url) else { return nil }
        // A blog link from a site's own homepage is that site's; show the site the profile named.
        let site = candidates.first { SiteCandidates.sameSite($0.origin, page.url) }?.origin ?? origin
        return SocialProfile(account: lookup.account, site: SiteProbe(origin: site, feedURL: feed),
                             trust: page.verified ? .verified(by: lookup.checkedBy) : .unverified)
    }

    /// True when one of the card's URL, social profile or IM values is exactly this account.
    static func contact(_ vcard: String, namesAccount account: Account, ref: ProfileRef) -> Bool {
        func normal(_ s: String) -> String {
            var t = s.trimmingCharacters(in: .whitespaces).lowercased()
            for prefix in ["acct:", "impp:", "xmpp:"] where t.hasPrefix(prefix) { t = String(t.dropFirst(prefix.count)) }
            while t.hasSuffix("/") { t.removeLast() }
            if t.hasPrefix("@") { t.removeFirst() }
            return t
        }
        let wanted: Set<String> = [normal(account.url), normal(ref.acct)]
        return VCard.parse(vcard)
            .filter { ["URL", "SOCIALPROFILE", "X-SOCIALPROFILE", "IMPP"].contains($0.name) }
            .contains { wanted.contains(normal($0.value)) }
    }
}

private final class LastStep: @unchecked Sendable {
    private let lock = NSLock()
    private var step: LoadStep
    init(_ step: LoadStep) { self.step = step }
    func set(_ s: LoadStep) { lock.withLock { step = s } }
    func get() -> LoadStep { lock.withLock { step } }
}
