import Foundation
import Testing
@testable import Transport

struct FrameTests {
    private func parse(_ pieces: Data...) throws -> [Frame] {
        var parser = FrameParser()
        var frames: [Frame] = []
        for piece in pieces {
            parser.append(piece)
            while let frame = try parser.next() { frames.append(frame) }
        }
        return frames
    }

    @Test func hasTheAgreedLayout() throws {
        #expect(try Frame(.request, Data("abc".utf8)).bytes == Data([1, 1, 0, 0, 0, 3, 97, 98, 99]))
        #expect(try Frame(.acknowledgement).bytes == Data([1, 2, 0, 0, 0, 0]))
        #expect(try Frame(.reply, Data(count: 0x010203)).bytes.prefix(6) == Data([1, 3, 0, 1, 2, 3]))
    }

    @Test func putsACutFrameTogether() throws {
        let frame = try Frame(.request, Data("hello".utf8))
        for cut in 0...frame.bytes.count {
            #expect(try parse(frame.bytes.prefix(cut), Data(frame.bytes.dropFirst(cut))) == [frame])
        }
        #expect(try parse(frame.bytes.dropLast()).isEmpty)
    }

    @Test func tellsTwoFramesInOnePieceApart() throws {
        let first = try Frame(.acknowledgement), second = try Frame(.reply, Data("yes".utf8))
        #expect(try parse(first.bytes + second.bytes + second.bytes.prefix(7)) == [first, second])
    }

    @Test(arguments: [
        ([0, 1, 0, 0, 0, 1], Frame.Failure.wrongVersion),
        ([2, 1, 0, 0, 0, 1], .wrongVersion),
        ([1, 0, 0, 0, 0, 1], .unknownKind),
        ([1, 4, 0, 0, 0, 1], .unknownKind),
        ([1, 1, 0, 16, 0, 1], .tooLarge),           // one byte over, told by the header alone
        ([1, 1, 255, 255, 255, 255], .tooLarge),
        ([1, 1, 0, 0, 0, 0], .wrongPayload),
        ([1, 3, 0, 0, 0, 0], .wrongPayload),
        ([1, 2, 0, 0, 0, 1, 7], .wrongPayload),
    ] as [([UInt8], Frame.Failure)])
    func refusesABadHeader(bytes: [UInt8], failure: Frame.Failure) {
        #expect(throws: failure) { try parse(Data(bytes)) }
    }

    @Test func refusesToMakeABadFrame() throws {
        #expect(throws: Frame.Failure.tooLarge) { try Frame(.request, Data(count: Frame.payloadLimit + 1)) }
        #expect(throws: Frame.Failure.wrongPayload) { try Frame(.reply) }
        #expect(throws: Frame.Failure.wrongPayload) { try Frame(.acknowledgement, Data([1])) }
        let largest = try Frame(.request, Data(count: Frame.payloadLimit))
        #expect(try parse(largest.bytes) == [largest])
    }

    @Test func anEnvelopeKeepsItsBytes() throws {
        let envelope = Envelope(body: Data([0, 255, 10, 34]), labels: ["A": "é", "B": ""])
        #expect(try Envelope(decoding: envelope.encoded()) == envelope)
        #expect(throws: (any Error).self) { try Envelope(decoding: Data("junk".utf8)) }
    }
}
