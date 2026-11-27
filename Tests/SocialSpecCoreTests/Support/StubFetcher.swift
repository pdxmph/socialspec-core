import Foundation
@testable import SocialSpecCore

struct StubResponse {
    var status: Int = 200
    var body: String
    var contentType: String = "text/plain"
    var finalURL: String? = nil
}

/// A `Fetching` that answers from a table keyed by absolute URL; anything else is a 404.
final class StubFetcher: Fetching, @unchecked Sendable {
    private let routes: [String: StubResponse]
    private let lock = NSLock()
    private var _requested: [URL] = []
    var requested: [URL] { lock.withLock { _requested } }

    init(_ routes: [String: StubResponse]) { self.routes = routes }

    func get(_ url: URL) async -> FetchResult {
        lock.withLock { _requested.append(url) }
        guard let r = routes[url.absoluteString] else {
            return FetchResult(status: 404, body: Data(), finalURL: url, contentType: "text/html")
        }
        return FetchResult(status: r.status, body: Data(r.body.utf8),
                           finalURL: r.finalURL.flatMap(URL.init(string:)) ?? url, contentType: r.contentType)
    }
}

/// A fixture file's text, from Tests/SocialSpecCoreTests/Fixtures.
func fixture(_ name: String) -> String {
    let url = Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil)!
    return try! String(contentsOf: url, encoding: .utf8)
}
