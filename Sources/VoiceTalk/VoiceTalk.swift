import Foundation

/// With nothing to make or to say for so long, `notch-voice` ends by itself. The hub knows it, and asks nothing of one that is about to go.
public enum VoiceRest { public static let time = Duration.seconds(20) }

/// What the hub says to `notch-voice`: one JSON object on a line.
public enum VoiceRequest: Codable, Equatable, Sendable {
    case prepare(id: UUID, text: String)
    case play(id: UUID)
    case cancel(id: UUID)
}

/// What `notch-voice` says to that, in the same way. A `cancel` is answered only when there was still something to cancel.
public enum VoiceAnswer: Codable, Equatable, Sendable {
    case ready(id: UUID, seconds: Double)
    case finished(id: UUID)
    case cancelled(id: UUID)
    case failed(id: UUID, why: VoiceFault)

    public var id: UUID {
        switch self { case .ready(let id, _), .finished(let id), .cancelled(let id), .failed(let id, _): id }
    }
}

public enum VoiceFault: String, Codable, Error, Sendable {
    case busy, text, gone, modelMissing, modelDamaged, output, engine
}

/// The lines on a pipe, as they come in pieces.
public struct VoiceLines: Sendable {
    /// Far more than any message has. Somebody who goes on without an end of line is not one of us.
    public static let longest = 16_384
    public struct TooLong: Error {}

    private var rest = Data()

    public init() {}

    public static func line(_ message: some Encodable) -> Data {
        // Ids, short texts and finite numbers: there is nothing in them that could fail.
        (try? JSONEncoder().encode(message)).map { $0 + Data("\n".utf8) } ?? Data()
    }

    /// The lines that are whole now.
    public mutating func take(_ piece: Data) throws(TooLong) -> [Data] {
        rest.append(piece)
        var lines = rest.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).map { Data($0) }
        rest = lines.removeLast()
        guard rest.count <= Self.longest, lines.allSatisfy({ $0.count <= Self.longest }) else { throw TooLong() }
        return lines
    }
}
