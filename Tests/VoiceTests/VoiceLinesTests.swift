import Foundation
import Testing
import VoiceTalk

struct VoiceLinesTests {
    private let id = UUID()

    @Test func everyMessageComesThroughAsItWasSaid() throws {
        let said: [VoiceRequest] = [.prepare(id: id, text: "a \"b\"\u{2028}ї"), .play(id: id), .cancel(id: id)]
        let answered: [VoiceAnswer] = [.ready(id: id, seconds: 1.5), .finished(id: id), .cancelled(id: id), .failed(id: id, why: .modelMissing)]
        var lines = VoiceLines()
        #expect(try lines.take(said.map { VoiceLines.line($0) }.reduce(Data(), +)).map { try JSONDecoder().decode(VoiceRequest.self, from: $0) } == said)
        #expect(try lines.take(answered.map { VoiceLines.line($0) }.reduce(Data(), +)).map { try JSONDecoder().decode(VoiceAnswer.self, from: $0) } == answered)
        #expect(answered.allSatisfy { $0.id == id })
    }

    @Test func aLineIsWholeOnlyAtItsEnd() throws {
        var lines = VoiceLines()
        #expect(try lines.take(Data("ab".utf8)) == [])
        #expect(try lines.take(Data("c\nde\nf".utf8)) == [Data("abc".utf8), Data("de".utf8)])
        #expect(try lines.take(Data("\n".utf8)) == [Data("f".utf8)])
    }

    @Test func whoeverGoesOnWithoutEndIsNotHeardOut() {
        let most = Data(repeating: 97, count: VoiceLines.longest)
        var lines = VoiceLines()
        #expect(throws: Never.self) { try lines.take(most) }
        #expect(throws: VoiceLines.TooLong.self) { try lines.take(Data("a".utf8)) }
        var whole = VoiceLines()
        #expect(throws: VoiceLines.TooLong.self) { try whole.take(most + Data("a\n".utf8)) }
    }
}
