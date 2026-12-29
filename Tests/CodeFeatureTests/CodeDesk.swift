import AppKit
@testable import CodeFeature
@testable import CodeHosts
import Foundation
@testable import HubKit
@testable import NotchShell
import SwiftUI
import Synchronization
import TestSupport

/// A host that says what a test wants, when it wants it.
final class FakeHost: CodeHost {
    private struct State { var asked = 0, ended = 0, isHeld = false, answer = CodeAnswer.told(CodeReport(mine: [], asked: [], builds: [])) }
    private let state = Mutex(State())
    let login: CodeLogin

    init(_ host: String = "GitHub", profile: String? = nil) { login = CodeLogin(host: host, profile: profile) }

    var asked: Int { state.withLock { $0.asked } }
    var ended: Int { state.withLock { $0.ended } }
    func say(_ answer: CodeAnswer) { state.withLock { $0.answer = answer } }
    func say(mine: [CodeItem]? = [], asked: [CodeItem]? = [], builds: [CodeItem]? = []) { say(.told(CodeReport(mine: mine, asked: asked, builds: builds))) }
    func hold(_ isHeld: Bool) { state.withLock { $0.isHeld = isHeld } }

    func look() async -> CodeAnswer {
        state.withLock { $0.asked += 1 }
        while state.withLock({ $0.isHeld }), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(1)) }
        return state.withLock { $0.ended += 1; return $0.answer }
    }
}

/// The Mac's word on whether asking is of use.
final class FakeNews: CodeNews {
    private let listener = Mutex<AsyncStream<CodeSignal>.Continuation?>(nil)
    func signals() -> AsyncStream<CodeSignal> { AsyncStream { continuation in listener.withLock { $0 = continuation } } }
    func say(_ signal: CodeSignal) { listener.withLock { _ = $0?.yield(signal) } }
    var isHeard: Bool { listener.withLock { $0 != nil } }
}

/// The module with its time in a test's hand.
@MainActor
final class CodeDesk {
    /// Waits that end when the test moves the time past them.
    private final class Waits: Sendable {
        private let state = Mutex((asked: [TimeInterval](), isOver: false, isWaiting: false))
        var isWaiting: Bool { state.withLock { $0.isWaiting } }
        var asked: [TimeInterval] { state.withLock { $0.asked } }
        func end() { state.withLock { $0.isOver = true } }
        func wait(_ time: TimeInterval) async throws {
            state.withLock { $0.asked.append(time); $0.isOver = false; $0.isWaiting = true }
            defer { state.withLock { $0.isWaiting = false } }
            while true {
                try await Task.sleep(for: .milliseconds(1)) // throws in one that was given up
                if state.withLock({ state in defer { state.isOver = false }; return state.isOver }) { return }
            }
        }
    }

    private final class Present: Sendable {
        let hosts: Mutex<[FakeHost]>
        init(_ hosts: [FakeHost]) { self.hosts = Mutex(hosts) }
    }

    static let start = Date(timeIntervalSince1970: 1_798_391_700) // 2026-12-27 17:15 UTC
    var now = CodeDesk.start
    let news = FakeNews()
    let changes = ModuleChanges()
    private(set) var opened: [URL] = []
    var canOpen = true
    private(set) var told = 0
    private let waits = Waits()
    private let present: Present
    private var running: Task<Void, Never>?
    private(set) lazy var store = CodeStore(
        hosts: { [present] in present.hosts.withLock { $0 } }, news: news, putAway: putAway, now: { [weak self] in self?.now ?? CodeDesk.start }, wait: { [waits] in try await waits.wait($0) }
    ) { [weak self, changes] in
        self?.told += 1
        changes.tell()
    }
    private(set) lazy var module = HubModule.code(store, changes: changes, needs: "Needs a login.") { [weak self] url in
        self?.opened.append(url)
        return self?.canOpen ?? false
    }

    private let putAway: PutAway

    init(putAway: PutAway = PutAway(), _ hosts: [FakeHost]) { (present, self.putAway) = (Present(hosts), putAway) }
    convenience init(_ hosts: FakeHost...) { self.init(hosts) }

    func setHosts(_ hosts: FakeHost...) { present.hosts.withLock { $0 = hosts } }

    var waited: [TimeInterval] { waits.asked }
    var isWaiting: Bool { waits.isWaiting }
    /// Time goes on, and the wait that ends by then is over.
    func pass(_ seconds: TimeInterval) {
        now += seconds
        waits.end()
    }

    func run() { running = Task { await store.follow() } }
    func stop() async {
        running?.cancel()
        await running?.value
    }

    /// The hub of the app with this module alone in it, on displays far away from the real ones: 9 has a notch.
    func shell(isContrast: Bool = false) -> NotchShell<AnyView> {
        let hub = ModuleHub([module])
        let screens = [
            Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32))),
            Screen(id: 10, frame: CGRect(x: -17000, y: -20000, width: 1920, height: 1080)),
        ]
        let shell = NotchShell(
            signal: hub.signal, surroundings: Surroundings(screens: { screens }, pointer: { CGPoint(x: -19244, y: -19500) }, announce: { _ in }), onOpen: { hub.opened() }, onClose: { hub.seen() }
        ) { page, dismiss in
            AnyView(HubView(hub: hub, page: page, dismiss: dismiss).environment(\._colorSchemeContrast, isContrast ? .increased : .standard))
        }
        shell.arrange()
        hub.start { shell.show($0) }
        return shell
    }

    static func item(
        _ number: Int, _ title: String = "Paint the rocket", _ state: CodeBuild.State? = .passed, _ standing: CodeRequest.Standing = .open, role: CodeRequest.Role = .author,
        isDraft: Bool = false, host: String = "GitHub", project: String = "acme/rocket", commit: String = "c1", ago minutes: Double = 5, since began: Double? = nil,
        asksForChanges: Bool = false, knowsConflict: Bool = true, from now: Date = start
    ) -> CodeItem {
        let mark = host == "GitHub" ? "#" : "!"
        return CodeItem(
            id: .init(host: host, project: project, name: "\(mark)\(number)"), title: title, link: CodeLink("https://example.org/\(number)", on: "example.org"), commit: commit,
            changed: now - minutes * 60, build: state.map { CodeBuild($0, since: now - minutes * 60) }, 
            request: CodeRequest(role: role, isDraft: isDraft, standing: standing, asksForChanges: asksForChanges, knowsConflict: knowsConflict, since: began.map { now - $0 * 60 })
        )
    }

    static func branch(_ state: CodeBuild.State, project: String = "acme/moon", host: String = "GitHub", commit: String = "b1", ago minutes: Double = 5, from now: Date = start) -> CodeItem {
        CodeItem(
            id: .init(host: host, project: project, name: "main"), title: "main", link: CodeLink("https://example.org/b", on: "example.org"), commit: commit,
            changed: now - minutes * 60, build: CodeBuild(state, since: now - minutes * 60), request: nil
        )
    }
}

/// Buttons as VoiceOver finds and presses them.
extension NSPanel {
    func button(_ beginning: String) -> NSObject? {
        AccessibleTree(self).elements.first { $0.value(forKey: "accessibilityRole") as? String == "AXButton" && $0.words?.hasPrefix(beginning) == true }
    }
}

extension NSObject {
    var words: String? { value(forKey: "accessibilityLabel") as? String }
    @MainActor func press() { perform(#selector(NSAccessibilityElement.accessibilityPerformPress)) }
}
