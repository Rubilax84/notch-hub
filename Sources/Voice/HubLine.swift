import Foundation
import VoiceTalk

/// The two pipes to the hub.
enum HubLine {
    /// What it says, until it has no more to say: also when the hub is gone, or says what nobody understands.
    static func requests(from input: Int32) -> AsyncStream<VoiceRequest> {
        AsyncStream { requests in
            Thread.detachNewThread {
                var lines = VoiceLines(), piece = [UInt8](repeating: 0, count: 4096)
                while true {
                    let count = read(input, &piece, piece.count)
                    if count < 0, errno == EINTR { continue }
                    guard count > 0, let whole = try? lines.take(Data(piece[..<count])) else { break }
                    let said = whole.map { try? JSONDecoder().decode(VoiceRequest.self, from: $0) }
                    for request in said.prefix(while: { $0 != nil }) { requests.yield(request!) }
                    if said.contains(where: { $0 == nil }) { break }
                }
                requests.finish()
            }
        }
    }

    /// Short enough to go out in one piece.
    static func say(_ answer: VoiceAnswer, to output: Int32) {
        let line = VoiceLines.line(answer)
        _ = line.withUnsafeBytes { write(output, $0.baseAddress, $0.count) }
    }
}
