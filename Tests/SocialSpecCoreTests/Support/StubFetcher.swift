import Foundation
@testable import SocialSpecCore

struct StubResponse {
    var status: Int = 200
    var body: String
    var contentType: String = "text/plain"
    var finalURL: String? = nil
    var delay: Duration? = nil
}

/// A `Fetching` that answers from a table keyed by absolute URL; anything else is a 404.
final class StubFetcher: Fetching, @unchecked Sendable {
    private let routes: [String: StubResponse]
    private let lock = NSLock()
    private var _requested: [URL] = []
    var requested: [URL] { lock.withLock { _requested } }
    private var _requestedHeaders: [URL: [String: String]] = [:]
    var requestedHeaders: [URL: [String: String]] { lock.withLock { _requestedHeaders } }

    private let networkFailure: Bool

    /// With `networkFailure`, an unrouted URL fails like a dropped connection (status 0) instead of a 404.
    init(_ routes: [String: StubResponse], networkFailure: Bool = false) {
        self.routes = routes
        self.networkFailure = networkFailure
    }

    func get(_ url: URL, headers: [String: String]) async -> FetchResult {
        lock.withLock { _requested.append(url); _requestedHeaders[url] = headers }
        if let delay = routes[url.absoluteString]?.delay { try? await Task.sleep(for: delay) }
        guard let r = routes[url.absoluteString] else {
            if networkFailure { return FetchResult(status: 0, body: nil, finalURL: url, contentType: "") }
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

import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

extension ImageDecoding {
    /// A blank PNG of the given size, for decoding tests.
    static func testPNG(width: Int, height: Int) -> Data? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let image = ctx.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}
