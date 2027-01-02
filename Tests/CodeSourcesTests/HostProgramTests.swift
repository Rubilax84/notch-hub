import Foundation
@testable import HostPrograms
@testable import Programs
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct ProgramOutcomeTests {
    private let hosts: FakeHosts
    init() throws { hosts = try FakeHosts() }

    private func call(_ script: String, until: (@Sendable (Data) -> Bool)? = nil) throws -> ProgramCall {
        try hosts.program("p", script)
        return ProgramCall(hosts.folder.file("bin/p"), [], environment: ["PATH": "/usr/bin:/bin"], within: .seconds(20), until: until)
    }

    @Test func tellsWhatWasPrintedAndHowItEnded() async throws {
        #expect(try await call("printf well").outcome() == .init(printed: Data("well".utf8), code: 0))
        #expect(try await call("printf ill; exit 4").outcome() == .init(printed: Data("ill".utf8), code: 4))
        #expect(try await call("printf ill; kill -9 $$").outcome() == .init(printed: Data("ill".utf8), code: nil))
        #expect(try await call("printf ill; exit 4").answer() == nil)
        #expect(try await call("printf ill; kill -9 $$").answer() == nil)
        #expect(try await call("printf well").answer() == Data("well".utf8))
    }

    @Test func oneThatIsEndedOnceItHasAnsweredEndedWell() async throws {
        #expect(try await call("printf well; sleep 60") { !$0.isEmpty }.outcome() == .init(printed: Data("well".utf8), code: 0))
        #expect(try await call("exit 0") { !$0.isEmpty }.outcome() == nil)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct HostProgramTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func said(_ status: Int, _ body: String = "{}", _ headers: String...) throws -> HostReply {
        HostReply(try #require(HostResponse(Data(reply(body, status: status, headers: headers).utf8))), now: now)
    }

    @Test func readsTheHeadAndTheBody() throws {
        let response = try #require(HostResponse(Data(reply("{\"a\":\"b\r\n\r\nc\"}", headers: ["Etag: \"a:b\""]).utf8)))
        #expect(response.status == 200 && String(decoding: response.body, as: UTF8.self) == "{\"a\":\"b\r\n\r\nc\"}")
        for text in ["", "{}", "HTTP/2.0 200 OK\n", "HTTP/2.0\r\n\r\n", "HTTP/2.0 many\r\n\r\n", "Date: 200 x\r\n\r\n{}", "\r\n\r\n"] {
            #expect(HostResponse(Data(text.utf8)) == nil, "\(text)")
        }
    }

    @Test func eachStatusIsOneKindOfAnswer() throws {
        #expect(try said(200) == .told(Data("{}".utf8), opens: nil) && said(401) == .signedOut)
        #expect(try said(404) == .declined && said(403) == .declined && said(400) == .declined)
        #expect(try said(500) == .silent && said(502) == .silent && said(304) == .silent)
    }

    @Test func aRefusalSaysHowLongItLasts() throws {
        #expect(try said(429) == .refused(until: nil))
        #expect(try said(429, "{}", "Retry-After: 30") == .refused(until: now + 30))
        #expect(try said(429, "{}", "RateLimit-Remaining: 0", "RateLimit-Reset: 1000500") == .refused(until: now + 500), "as GitLab writes it")
        #expect(try said(403, "{}", "X-RateLimit-Remaining: 0", "X-RateLimit-Reset: 1000500") == .refused(until: now + 500), "as GitHub does")
        #expect(try said(403, "{}", "X-RateLimit-Remaining: 7", "X-RateLimit-Reset: 1000500") == .declined)
        #expect(try said(403, "You have exceeded a secondary rate limit") == .refused(until: nil))
        #expect(try said(200, "{}", "X-RateLimit-Remaining: 0", "X-RateLimit-Reset: 1000500") == .told(Data("{}".utf8), opens: now + 500))
    }

    /// The wait goes into a clock, which ends the app for what is no number or has no end.
    @Test func noHostIsWaitedForWithoutEnd() throws {
        let day = 86_400.0
        #expect(try said(429, "{}", "Retry-After: nan") == .refused(until: nil))
        for text in ["inf", "1e300", "86401"] { #expect(try said(429, "{}", "Retry-After: \(text)") == .refused(until: now + day), "\(text)") }
        #expect(try said(429, "{}", "Retry-After: 0") == .refused(until: now))
        #expect(try said(429, "{}", "Retry-After: 86400") == .refused(until: now + day))
        #expect(try said(429, "{}", "RateLimit-Remaining: 0", "RateLimit-Reset: nan") == .refused(until: nil))
        #expect(try said(429, "{}", "RateLimit-Remaining: 0", "RateLimit-Reset: inf") == .refused(until: now + day))
        #expect(try said(429, "{}", "RateLimit-Remaining: 0", "RateLimit-Reset: 5") == .refused(until: Date(timeIntervalSince1970: 5)), "one that is over already is no wait")
        #expect(try said(429, "{}", "RateLimit-Remaining: nan", "RateLimit-Reset: 1000500") == .refused(until: nil))
    }

    @Test func aProgramThatFailsHangsOrFindsNoLogin() async throws {
        let hosts = try FakeHosts()
        func ask(_ script: String, signedOutCode: Int32? = 4) async throws -> HostReply {
            try hosts.program("p", script)
            return await HostProgram(hosts.folder.file("bin/p"), environment: [:], signedOutCode: signedOutCode, limit: script.hasPrefix("sleep") ? .milliseconds(700) : .seconds(30)).ask(["x", "y"]) // macOS looks a new program over before it runs
        }
        #expect(try await ask("exit 4") == .signedOut)
        #expect(try await ask("exit 4", signedOutCode: nil) == .silent)
        #expect(try await ask("exit 1") == .silent)
        #expect(try await ask("exit 0") == .silent)
        #expect(try await ask("sleep 60") == .silent)
        #expect(try await ask("kill -9 $$", signedOutCode: nil) == .silent, "to be killed is no number at all")
        #expect(try await ask(#"printf 'HTTP/2.0 200 OK\n\r\n\r\n%s' "$*""#) == .told(Data("api --include x y".utf8), opens: nil))
        #expect(await HostProgram(hosts.folder.file("bin/nobody"), environment: [:]).ask([]) == .silent)
    }

    @Test func aListKeepsWhatIsUnderstoodOfIt() {
        let list = HostJSON.decode(HostList<Int>.self, from: Data(#"[1, null, "two", 3]"#.utf8))
        #expect(list?.entries == [1, 3] && list?.isWhole == false)
        #expect(HostJSON.decode(HostList<Int>.self, from: Data("[1, 3]".utf8))?.isWhole == true)
        #expect(HostJSON.decode(HostList<Int>.self, from: Data("{}".utf8)) == nil)
        let dates = HostJSON.decode([Date].self, from: Data(#"["2026-12-27T17:15:00Z", "2026-12-27T17:15:00.500Z"]"#.utf8))
        #expect(dates == [at("2026-12-27T17:15:00Z"), at("2026-12-27T17:15:00Z") + 0.5])
        #expect(HostJSON.decode([Date].self, from: Data(#"["yesterday"]"#.utf8)) == nil)
    }
}
