import Foundation
@testable import RemoteHosts
import Synchronization
import Testing
import TestSupport
import Transport

/// Gives out the lines it has, one after the other, and then none.
private final class FakeLines: RemoteLines {
    private let lines: Mutex<[FakeLine?]>
    private let asked = Mutex<[String]>([])
    init(_ lines: [FakeLine?]) { self.lines = Mutex(lines) }
    var hosts: [String] { asked.withLock { $0 } }
    func open(to host: RemoteHost) -> (any RemoteLine)? {
        asked.withLock { $0.append(host.name) }
        return lines.withLock { $0.isEmpty ? nil : $0.removeFirst() }
    }
}

@Suite(.timeLimit(.minutes(1)))
struct RemoteServerTests {
    private let clock = TestClock()
    private let told = Told()

    private final class Told: Sendable {
        private let states = Mutex<[RemoteState]>([]), links = Mutex<(begun: Int, ended: Int)>((0, 0))
        var all: [RemoteState] { states.withLock { $0 } }
        var served: [Int] { links.withLock { [$0.begun, $0.ended] } }
        func tell(_ state: RemoteState) { states.withLock { $0.append(state) } }
        /// Runs until the link is over, as whoever reads its requests does.
        func serve(_ link: RemoteLink) async {
            links.withLock { $0.begun += 1 }
            for await _ in link.requests {}
            links.withLock { $0.ended += 1 }
        }
    }

    private func run(_ lines: FakeLines) -> Task<Void, Never> {
        let server = RemoteServer(RemoteHost("dev-vm")!, over: lines, clock: clock) { [told] in told.tell($0) }
        return Task { [told] in await server.run { await told.serve($0) } }
    }

    private func waitsFor(_ seconds: Int, _ lines: FakeLines, opened: Int) async {
        #expect(await eventually { clock.sleeping == 1 })
        clock.advance(by: .milliseconds(seconds * 1000 - 1))
        try? await Task.sleep(for: .milliseconds(10))
        #expect(lines.hosts.count == opened)
        clock.advance(by: .milliseconds(1))
        #expect(await eventually { lines.hosts.count == opened + 1 })
    }

    @Test func comesBackAfterEachEndAndWaitsLongerEachTime() async {
        let short = FakeLine(), long = FakeLine(), lines = FakeLines([short, nil, long])
        let running = run(lines)
        short.bring(.hello, RemoteFrame.nobody, "/home/dev")
        #expect(await eventually { told.all == [.connecting, .connected] && told.served == [1, 0] })
        short.stop()
        #expect(await eventually { told.all.last == .unreachable && told.served == [1, 1] })
        await waitsFor(2, lines, opened: 1)
        await waitsFor(5, lines, opened: 2)

        long.bring(.hello, RemoteFrame.nobody, "/home/dev")
        #expect(await eventually { told.all.last == .connected && clock.sleeping == 1 })
        for sign in 2...13 { // a minute
            clock.advance(by: .seconds(5))
            long.bring(.alive)
            #expect(await eventually { long.signs == sign && clock.sleeping == 1 })
        }
        long.stop()
        #expect(await eventually { told.all.last == .unreachable })
        await waitsFor(2, lines, opened: 3)
        #expect(told.all == [.connecting, .connected, .unreachable, .connecting, .unreachable, .connecting, .connected, .unreachable, .connecting, .unreachable])
        #expect(Set(lines.hosts) == ["dev-vm"])
        running.cancel()
        await running.value
        #expect(told.all.last == .off)
    }

    @Test func turnedOffItHangsUp() async {
        let line = FakeLine(), running = run(FakeLines([line]))
        line.bring(.hello, RemoteFrame.nobody, "/home/dev")
        #expect(await eventually { told.served == [1, 0] })
        running.cancel()
        await running.value
        #expect(line.isOver && told.served == [1, 1])
        #expect(told.all == [.connecting, .connected, .off])
    }

    /// Whoever serves a connection may be busy with something else than its requests.
    @Test func whoeverServesIsCalledOffWithTheConnection() async {
        let line = FakeLine(), lines = FakeLines([line]), told = told
        let server = RemoteServer(RemoteHost("dev-vm")!, over: lines, clock: clock) { told.tell($0) }
        let running = Task { await server.run { _ in while !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) } } }
        line.bring(.hello, RemoteFrame.nobody, "/home/dev")
        #expect(await eventually { told.all.last == .connected })
        line.stop()
        #expect(await eventually { told.all.last == .unreachable })
        running.cancel()
        await running.value
    }

    @Test func turnedOffWhileItConnectsItHangsUpToo() async {
        let line = FakeLine(), running = run(FakeLines([line]))
        #expect(await eventually { clock.sleeping == 1 })
        running.cancel()
        #expect(await eventually { line.isOver })
        line.stop(.ended(code: 3)) // no news any more
        await running.value
        #expect(told.all == [.connecting, .off])
    }

    @Test func takenOverItStaysAway() async {
        let line = FakeLine(), lines = FakeLines([line]), running = run(lines)
        line.bring(.hello, RemoteFrame.nobody, "/home/dev")
        line.bring(.takenOver)
        await running.value
        #expect(told.all == [.connecting, .connected, .takenOver] && lines.hosts.count == 1 && line.isOver)
    }

    @Test(arguments: [Int32(3), 126, 127])
    func withoutAHelperItDoesNotTryAgain(code: Int32) async {
        let line = FakeLine(), lines = FakeLines([line]), running = run(lines)
        line.stop(.ended(code: code))
        await running.value
        #expect(told.all == [.connecting, .needsSettingUp] && lines.hosts.count == 1)
    }

    @Test(arguments: [LineEnding.unreached, .ended(code: 0), .ended(code: 1), .ended(code: 4)])
    func whatElseEndsItIsTriedAgain(ending: LineEnding) async {
        let line = FakeLine(), lines = FakeLines([line]), running = run(lines)
        line.stop(ending)
        await waitsFor(2, lines, opened: 1)
        running.cancel()
        await running.value
        #expect(told.all.starts(with: [.connecting, .unreachable]))
    }

    /// As when a greeting is printed where the helper should speak.
    @Test func aServerThatSaysSomethingElseIsHungUpOn() async {
        let line = FakeLine(), lines = FakeLines([line]), running = run(lines)
        line.bring(.alive)
        #expect(await eventually { line.isOver })
        line.stop(.ended(code: 0))
        await waitsFor(2, lines, opened: 1)
        running.cancel()
        await running.value
        #expect(!told.all.contains(.connected))
    }

    @Test func aServerThatNeverSpeaksIsGivenUp() async {
        let line = FakeLine(), running = run(FakeLines([line]))
        #expect(await eventually { clock.sleeping == 1 })
        clock.advance(by: .milliseconds(59_999))
        try? await Task.sleep(for: .milliseconds(10))
        #expect(!line.isOver)
        clock.advance(by: .milliseconds(1))
        #expect(await eventually { line.isOver })
        line.stop()
        #expect(await eventually { told.all.last == .unreachable })
        running.cancel()
        await running.value
    }
}
