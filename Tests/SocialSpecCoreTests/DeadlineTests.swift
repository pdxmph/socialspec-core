import Foundation
import Testing
@testable import SocialSpecCore

@Suite struct DeadlineTests {
    @Test func returnsTheValueWhenItFinishesInTime() async {
        let v = await Deadline.run(.seconds(2)) { 42 }
        #expect(v == 42)
    }

    @Test func givesUpOnWorkThatIgnoresCancellation() async {
        let start = Date()
        let v: Int? = await Deadline.run(.milliseconds(100)) {
            // Finishes after 2 s whatever happens: cancellation can't hurry it.
            await withCheckedContinuation { c in
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { c.resume(returning: 1) }
            }
        }
        #expect(v == nil)
        #expect(Date().timeIntervalSince(start) < 1)
    }
}

@Suite struct LoaderDeadlineTests {
    let ref = ProfileRef(user: "jane", home: "example.social", viewedOn: nil)

    @Test func slowLookupTimesOutNamingTheServer() async {
        let stub = StubFetcher(["https://example.social/api/v1/accounts/lookup?acct=jane":
                                    StubResponse(body: "{}", delay: .seconds(5))])
        let loader = ProfileLoader(fetcher: stub, cache: ProbeCache())
        let start = Date()
        let out = await loader.load(ref, within: .milliseconds(200))
        guard case .timedOut(let host) = out else { Issue.record("expected timedOut, got \(out)"); return }
        #expect(host == "example.social")
        #expect(Date().timeIntervalSince(start) < 2)
    }

    @Test func slowSiteTimesOutNamingTheSite() async {
        let account = #"{"url":"https://example.social/@jane","acct":"jane","display_name":"Jane","note":"","fields":[{"name":"x","value":"<a href=\"https://slow.test/\">x</a>","verified_at":null}]}"#
        let stub = StubFetcher([
            "https://example.social/api/v1/accounts/lookup?acct=jane": StubResponse(body: account, contentType: "application/json"),
            "https://slow.test/.well-known/about.md": StubResponse(body: "# Hi", delay: .seconds(5)),
        ])
        let loader = ProfileLoader(fetcher: stub, cache: ProbeCache())
        let out = await loader.load(ref, within: .milliseconds(300))
        guard case .timedOut(let host) = out else { Issue.record("expected timedOut, got \(out)"); return }
        #expect(host == "slow.test")
    }

    @Test func reportsEachStep() async {
        let account = #"{"url":"https://example.social/@jane","acct":"jane","display_name":"Jane","note":"","fields":[{"name":"x","value":"<a href=\"https://one.test/\">x</a>","verified_at":null}]}"#
        let stub = StubFetcher([
            "https://example.social/api/v1/accounts/lookup?acct=jane": StubResponse(body: account, contentType: "application/json"),
            "https://one.test/.well-known/about.md": StubResponse(body: "# Hi"),
        ])
        let steps = Steps()
        _ = await ProfileLoader(fetcher: stub, cache: ProbeCache()).load(ref) { steps.add($0) }
        #expect(steps.all == [.lookingUp(host: "example.social"), .checkingSites(hosts: ["one.test"])])
    }

    @Test func timedOutMessageNamesTheHost() {
        #expect(ProfileOutcome.timedOut(waitingOn: "slow.test").message(for: ref)
                == "Gave up waiting for slow.test. It may be slow or down; try again later.")
    }

    @Test func stepLines() {
        #expect(LoadStep.lookingUp(host: "example.social").line == "Looking up the account on example.social…")
        #expect(LoadStep.checkingSites(hosts: ["one.test", "two.test"]).line == "Checking one.test, two.test…")
    }
}

final class Steps: @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [LoadStep] = []
    func add(_ s: LoadStep) { lock.withLock { steps.append(s) } }
    var all: [LoadStep] { lock.withLock { steps } }
}
