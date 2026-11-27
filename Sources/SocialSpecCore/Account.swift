import Foundation

/// The parts of a Mastodon API account this app reads.
public struct Account: Decodable, Sendable {
    public let url: String
    public let acct: String
    public let displayName: String
    /// The bio, as HTML.
    public let note: String
    public let fields: [Field]

    public struct Field: Decodable, Sendable {
        public let name: String
        /// HTML; links are `<a href>`.
        public let value: String
        /// Set when the account's server confirmed a rel=me link back from the page.
        public let verifiedAt: Date?
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) { return date }
            if let date = try? Date.ISO8601FormatStyle().parse(text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad date \(text)"))
        }
        return d
    }()
}

public typealias Field = Account.Field
