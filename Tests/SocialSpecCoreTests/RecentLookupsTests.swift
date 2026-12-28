import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct RecentLookupsTests {
    /// Fresh defaults kept in the temp folder. The suite name is a full path on purpose: a plain random name
    /// leaves a file in ~/Library/Preferences on every run, and enough of them jam macOS's preferences service.
    private func temporaryDefaults() -> UserDefaults {
        let file = FileManager.default.temporaryDirectory.appending(path: "test.recents-\(UUID().uuidString)")
        return UserDefaults(suiteName: file.path)!
    }

    private func store() -> RecentLookupStore {
        RecentLookupStore(defaults: temporaryDefaults())
    }

    private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }

    @Test func startsEmpty() {
        #expect(store().all().isEmpty)
    }

    @Test func newestFirst() {
        let s = store()
        s.record(handle: "a@one.social", name: "A", at: at(1))
        s.record(handle: "b@two.social", name: "B", at: at(2))
        #expect(s.all().map(\.handle) == ["b@two.social", "a@one.social"])
    }

    @Test func lookingSomeoneUpAgainMovesThemToTheTopWithTheNewName() {
        let s = store()
        s.record(handle: "a@one.social", name: "A", at: at(1))
        s.record(handle: "b@two.social", name: "B", at: at(2))
        s.record(handle: "A@One.Social", name: "A renamed", at: at(3))
        #expect(s.all().map(\.handle) == ["A@One.Social", "b@two.social"])
        #expect(s.all().first?.name == "A renamed")
    }

    @Test func keepsOnlyTheLimit() {
        let s = store()
        for i in 0..<(RecentLookupStore.limit + 5) {
            s.record(handle: "u\(i)@x.social", name: "U\(i)", at: at(TimeInterval(i)))
        }
        #expect(s.all().count == RecentLookupStore.limit)
        #expect(s.all().first?.handle == "u\(RecentLookupStore.limit + 4)@x.social")
    }

    @Test func removeAndClear() {
        let s = store()
        s.record(handle: "a@one.social", name: "A", at: at(1))
        s.record(handle: "b@two.social", name: "B", at: at(2))
        s.remove(handle: "b@two.social")
        #expect(s.all().map(\.handle) == ["a@one.social"])
        s.clear()
        #expect(s.all().isEmpty)
    }

    @Test func anEmptyNameFallsBackToTheHandle() {
        let s = store()
        s.record(handle: "a@one.social", name: "  ", at: at(1))
        #expect(s.all().first?.title == "a@one.social")
    }

    @Test func survivesUnreadableData() {
        let defaults = temporaryDefaults()
        defaults.set(Data("not json".utf8), forKey: RecentLookupStore.key)
        let s = RecentLookupStore(defaults: defaults)
        #expect(s.all().isEmpty)
        s.record(handle: "a@one.social", name: "A", at: at(1))
        #expect(s.all().count == 1)
    }

    @Test func aSecondStoreOnTheSameDefaultsSeesTheWrites() {
        let defaults = temporaryDefaults()
        RecentLookupStore(defaults: defaults).record(handle: "a@one.social", name: "A", at: at(1))
        #expect(RecentLookupStore(defaults: defaults).all().map(\.handle) == ["a@one.social"])
    }
}
