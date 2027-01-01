import CryptoKit
import Foundation
import Testing
import TestSupport
@testable import VoiceModel

@Suite(.timeLimit(.minutes(1)))
struct ModelKeeperTests {
    private let scratch: ScratchFolder
    private let data = Data((0..<1000).map { UInt8($0 % 251) })
    private let file: ModelFile

    init() throws {
        scratch = try ScratchFolder()
        file = ModelFile(name: "voice.onnx", size: 1000, digest: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
    }

    private var folder: URL { scratch.file("hub/voice") }
    private var place: URL { folder.appending(path: "voice.onnx") }
    private var pieces: [Data] { [data.prefix(10), data[10..<500], data[500...]].map { Data($0) } }
    private var whole: FakeServer.Answer { FakeServer.Answer(headers: ["Content-Length": "1000"], pieces: pieces) }
    private var isLeftBehind: Bool { FileManager.default.fileExists(atPath: folder.path) }

    private func keeper(_ answer: FakeServer.Answer) -> (keeper: ModelKeeper, source: URL) {
        let (source, settings) = FakeServer.place(answer)
        return (ModelKeeper(file, in: folder, from: source, settings: settings), source)
    }

    private func put(_ bytes: Data) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try bytes.write(to: place)
    }

    private func state(_ keeper: ModelKeeper) async -> ModelState? {
        var states = await keeper.states().makeAsyncIterator()
        return await states.next()
    }

    @Test func itIsFetchedOnceAndStays() async throws {
        let (keeper, source) = keeper(whole)
        #expect(await state(keeper) == .absent(canFetch: true))
        #expect(!isLeftBehind && FakeServer.requests(to: source).isEmpty, "nothing happens before somebody asks")
        async let first: Void = keeper.fetch()
        async let second: Void = keeper.fetch()
        _ = await (first, second)
        #expect(await state(keeper) == .ready)
        #expect(try Data(contentsOf: place) == data && FileManager.default.contentsOfDirectory(atPath: folder.path) == ["voice.onnx"])
        await keeper.fetch()
        let requests = FakeServer.requests(to: source)
        #expect(requests.map(\.url?.absoluteString) == [source.absoluteString + "voice.onnx"])
        #expect(requests.first?.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(await state(ModelKeeper(file, in: folder, from: nil)) == .ready, "the next start of the app finds it")
    }

    @Test func itIsToldHowFarItHasCome() async {
        var answer = whole
        answer.end = .never
        let (keeper, _) = keeper(answer)
        var states = await keeper.states().makeAsyncIterator()
        #expect(await states.next() == .absent(canFetch: true))
        let fetching = Task { await keeper.fetch() }
        var last = 0
        while last < 100, case .fetching(let percent) = await states.next() {
            #expect(percent >= last)
            last = percent
        }
        #expect(last == 100)
        await keeper.hasCome(50)
        #expect(await state(keeper) == .fetching(percent: 100), "it does not go back")
        await keeper.cancel()
        await fetching.value
        await keeper.hasCome(101)
        #expect(await state(keeper) == .absent(canFetch: true))
        #expect(!isLeftBehind)
    }

    @Test(arguments: [
        (404, nil, 1000, .whole, .unreachable), (302, "https://elsewhere.test/voice.onnx", 0, .whole, .unreachable),
        (200, nil, 1000, .broken, .unreachable), (200, nil, 999, .whole, .damaged), (200, nil, 1001, .never, .damaged),
    ] as [(Int, String?, Int, FakeServer.Answer.End, ModelFault)])
    func whatIsNotTheFileIsNotKept(status: Int, elsewhere: String?, count: Int, end: FakeServer.Answer.End, fault: ModelFault) async throws {
        let bytes = Data((data + Data([0])).prefix(count))
        let (keeper, source) = keeper(FakeServer.Answer(status: status, headers: elsewhere.map { ["Location": $0] } ?? [:], pieces: [bytes], end: end))
        await keeper.fetch()
        #expect(await state(keeper) == .broken(fault))
        #expect(!isLeftBehind && FakeServer.requests(to: source).count == 1)
        #expect(FakeServer.requests(to: URL(string: "https://elsewhere.test")!).isEmpty)
    }

    @Test func aLengthThatIsNotItsOwnIsRefusedBeforeAnythingComes() async {
        var answer = whole
        answer.headers = ["Content-Length": "1001"]
        answer.end = .never
        let (keeper, _) = keeper(answer)
        await keeper.fetch()
        #expect(await state(keeper) == .broken(.damaged))
    }

    @Test func aByteThatDiffersSpoilsIt() async {
        var answer = whole
        answer.pieces[1][0] ^= 1
        let (keeper, _) = keeper(answer)
        await keeper.fetch()
        #expect(await state(keeper) == .broken(.damaged))
        #expect(!isLeftBehind)
    }

    @Test func aFolderThatCannotBeWrittenIsTold() async throws {
        try Data().write(to: scratch.file("hub")) // a file where the folder should be
        let (keeper, source) = keeper(whole)
        await keeper.fetch()
        #expect(await state(keeper) == .broken(.disk))
        #expect(FakeServer.requests(to: source).isEmpty)
    }

    /// It can be tried again, also after it was cancelled, and what was left by an app that ended in the middle goes.
    @Test func afterAFailureItCanBeFetched() async throws {
        try put(Data("old".utf8))
        try Data("half".utf8).write(to: folder.appending(path: "voice.onnx.X.part"))
        var answer = whole
        answer.end = .never
        let (slow, _) = keeper(answer)
        let fetching = Task { await slow.fetch() }
        #expect(await eventually { await state(slow) == .fetching(percent: 100) })
        await slow.cancel()
        await fetching.value
        let (keeper, _) = keeper(whole)
        await keeper.fetch()
        #expect(await state(keeper) == .ready)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["voice.onnx"])
    }

    @Test func removingLeavesNothing() async throws {
        let (keeper, _) = keeper(whole)
        await keeper.fetch()
        await keeper.remove()
        #expect(await state(keeper) == .absent(canFetch: true))
        #expect(!isLeftBehind)
        var answer = whole
        answer.end = .never
        let (slow, _) = self.keeper(answer)
        let fetching = Task { await slow.fetch() }
        #expect(await eventually { await state(slow) == .fetching(percent: 100) })
        await slow.remove()
        await fetching.value
        #expect(await state(slow) == .absent(canFetch: true))
        #expect(!isLeftBehind)
    }

    @Test func withoutAPlaceNothingIsFetched() async {
        let keeper = ModelKeeper(file, in: folder, from: nil)
        #expect(await state(keeper) == .absent(canFetch: false))
        await keeper.fetch()
        #expect(await state(keeper) == .absent(canFetch: false))
        #expect(!isLeftBehind)
    }

    @Test func aFileOfAnotherSizeIsNotTheModel() async throws {
        try put(Data("abc".utf8))
        #expect(await state(ModelKeeper(file, in: folder, from: nil)) == .absent(canFetch: false))
    }

    /// Its size was right, so it passed for the model until somebody read it.
    @Test func itIsReadAgainWhenSomebodySaysItIsDamaged() async throws {
        try put(Data(count: 1000))
        let (keeper, _) = keeper(whole)
        #expect(await state(keeper) == .ready)
        await keeper.check()
        #expect(await state(keeper) == .broken(.damaged))
        await keeper.fetch()
        #expect(await state(keeper) == .ready)
        await keeper.check()
        #expect(await state(keeper) == .ready)
        try FileManager.default.removeItem(at: place)
        await keeper.check()
        #expect(await state(keeper) == .absent(canFetch: true))
    }

    @Test func aCheckDoesNotDisturbAFetch() async {
        var answer = whole
        answer.end = .never
        let (keeper, _) = keeper(answer)
        let fetching = Task { await keeper.fetch() }
        #expect(await eventually { await state(keeper) == .fetching(percent: 100) })
        await keeper.check()
        #expect(await state(keeper) == .fetching(percent: 100))
        await keeper.cancel()
        await fetching.value
    }

    /// It is read for a moment, and nobody waits for that before taking it away.
    @Test func aCheckDoesNotBringBackWhatWasTakenAway() async throws {
        let large = ModelFile(name: "voice.onnx", size: 64_000_000, digest: "0")
        for _ in 0..<5 {
            try put(Data(count: large.size))
            let keeper = ModelKeeper(large, in: folder, from: nil)
            let checking = Task { await keeper.check() }
            try await Task.sleep(for: .milliseconds(5))
            await keeper.remove()
            await checking.value
            #expect(await state(keeper) == .absent(canFetch: false))
        }
    }

    /// One that is cancelled before it has begun tells of its end before anybody listens.
    @Test(arguments: [ModelFault.unreachable, nil]) func theEndIsHeardHoweverEarlyItComes(fault: ModelFault?) async {
        let early = Ending(), late = Ending()
        early.tell(fault)
        #expect(await early.fault() == fault)
        let waiting = Task { await late.fault() }
        for _ in 0..<50 { await Task.yield() }
        late.tell(fault)
        #expect(await waiting.value == fault)
    }

    /// Two copies of the app: the one that began later gets it, and the other leaves it alone.
    @Test func twoAppsDoNotSpoilItForEachOther() async throws {
        var answer = whole
        answer.end = .never
        let (slow, _) = keeper(answer), (other, _) = keeper(whole)
        let fetching = Task { await slow.fetch() }
        #expect(await eventually { await state(slow) == .fetching(percent: 100) })
        await other.fetch()
        await slow.cancel()
        await fetching.value
        #expect(await state(other) == .ready)
        #expect(try Data(contentsOf: place) == data)
    }

    @Test(arguments: [
        ("https://a.test/voice/", true), ("http://a.test/voice/", false), ("file:///tmp/", false), ("https:", false), ("", false), (nil, false),
    ] as [(String?, Bool)])
    func onlyAPlaceWithASafeLineCounts(text: String?, counts: Bool) {
        #expect((URL.voiceSource(named: text) != nil) == counts)
        #expect(URL.voiceSource(of: Bundle(for: ScratchFolder.self)) == nil)
    }

    @Test func theModelIsTheOneTheScriptMakes() throws {
        let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../scripts/make-voice-model.py")
        let text = try String(contentsOf: script, encoding: .utf8)
        #expect(text.contains("NAME = \"\(ModelFile.kokoro.name)\"") && text.contains("RESULT = \"\(ModelFile.kokoro.digest)\""))
        #expect(URL.voiceModels.path(percentEncoded: false).hasSuffix("/Library/Application Support/NotchHub/voice/"))
    }
}
