import Foundation

/// What a request carries: bytes as they were found, with named values beside them.
public struct Envelope: Codable, Equatable, Sendable {
    public let body: Data
    public let labels: [String: String]

    public init(body: Data, labels: [String: String]) {
        self.body = body
        self.labels = labels
    }

    public init(decoding data: Data) throws {
        self = try PropertyListDecoder().decode(Self.self, from: data)
    }

    /// A binary list keeps the bytes as they are.
    public func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }
}
