import Foundation

/// Someone this device looked up and found.
public struct RecentLookup: Codable, Equatable, Identifiable, Sendable {
    /// `user@server`, what a lookup takes.
    public let handle: String
    public let name: String
    public let date: Date

    public var id: String { handle.lowercased() }
    /// The name to show; the handle when the account has no display name.
    public var title: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? handle : trimmed
    }
}

/// The last few people looked up, newest first, kept in `UserDefaults` on this device only. The app and its
/// share extension share one list by opening the same App Group suite (`RecentLookupStore.shared`).
public struct RecentLookupStore {
    public static let limit = 20
    static let key = "recentLookups"

    let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The store in an App Group suite, or nil when the suite can't be opened (no App Group entitlement).
    public init?(appGroup: String) {
        guard let defaults = UserDefaults(suiteName: appGroup) else { return nil }
        self.init(defaults: defaults)
    }

    public func all() -> [RecentLookup] {
        guard let data = defaults.data(forKey: Self.key),
              let list = try? JSONDecoder().decode([RecentLookup].self, from: data) else { return [] }
        return list
    }

    /// Puts this person at the top, replacing an earlier entry for the same handle (any case).
    public func record(handle: String, name: String, at date: Date = .now) {
        let entry = RecentLookup(handle: handle, name: name, date: date)
        save([entry] + all().filter { $0.id != entry.id })
    }

    public func remove(handle: String) {
        save(all().filter { $0.id != handle.lowercased() })
    }

    public func clear() {
        defaults.removeObject(forKey: Self.key)
    }

    private func save(_ list: [RecentLookup]) {
        guard let data = try? JSONEncoder().encode(Array(list.prefix(Self.limit))) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
