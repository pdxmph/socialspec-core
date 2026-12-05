import Foundation

/// One HTTP GET's outcome. `status` is 0 for a network failure, a timeout or an oversized body.
public struct FetchResult: Sendable {
    public let status: Int
    public let body: Data?
    public let finalURL: URL
    /// Lowercased, without parameters: `text/html`, not `Text/HTML; charset=utf-8`.
    public let contentType: String
    /// Response headers, with lowercased names: `etag`, `last-modified`.
    public let headers: [String: String]

    public init(status: Int, body: Data?, finalURL: URL, contentType: String, headers: [String: String] = [:]) {
        self.status = status
        self.body = body
        self.finalURL = finalURL
        self.contentType = contentType
        self.headers = headers
    }

    /// A conditional GET found nothing new (HTTP 304).
    public var isNotModified: Bool { status == 304 }

    static func failed(_ url: URL) -> FetchResult {
        FetchResult(status: 0, body: nil, finalURL: url, contentType: "")
    }

    /// The body as UTF-8, falling back to ISO Latin-1.
    public var text: String? {
        guard let body else { return nil }
        return String(data: body, encoding: .utf8) ?? String(data: body, encoding: .isoLatin1)
    }
}

public protocol Fetching: Sendable {
    /// `headers` are sent with the request; they cannot replace the fetcher's `User-Agent`.
    func get(_ url: URL, headers: [String: String]) async -> FetchResult
}

public extension Fetching {
    func get(_ url: URL) async -> FetchResult { await get(url, headers: [:]) }
}

/// Fetches with a whole-request deadline, a size cap and the app's User-Agent.
public struct URLSessionFetcher: Fetching {
    let timeout: TimeInterval
    let maxBytes: Int
    let userAgent: String
    let session: URLSession

    /// No cache in memory or on disk, so nothing fetched outlives the request.
    public static let defaultSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    public init(timeout: TimeInterval = 10, maxBytes: Int = 2_000_000,
                userAgent: String = SocialSpecCore.userAgent, session: URLSession = URLSessionFetcher.defaultSession) {
        self.timeout = timeout
        self.maxBytes = maxBytes
        self.userAgent = userAgent
        self.session = session
    }

    public func get(_ url: URL, headers: [String: String]) async -> FetchResult {
        await Deadline.run(.seconds(timeout)) { await fetch(url, headers: headers) } ?? .failed(url)
    }

    private func fetch(_ url: URL, headers: [String: String]) async -> FetchResult {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        for (name, value) in headers where name.lowercased() != "user-agent" {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { return .failed(url) }
            if http.expectedContentLength > Int64(maxBytes) { return .failed(url) }
            var data = Data()
            data.reserveCapacity(Int(min(max(http.expectedContentLength, 0), Int64(maxBytes))))
            for try await byte in bytes {
                data.append(byte)
                if data.count > maxBytes { return .failed(url) }
            }
            let type = (http.value(forHTTPHeaderField: "Content-Type") ?? "")
                .split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
            var responseHeaders: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String, let value = value as? String { responseHeaders[key.lowercased()] = value }
            }
            return FetchResult(status: http.statusCode, body: data, finalURL: http.url ?? url,
                               contentType: type, headers: responseHeaders)
        } catch {
            return .failed(url)
        }
    }
}
