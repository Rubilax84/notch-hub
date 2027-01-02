@testable import AgentsFeature
import AppKit
import ClaudeAdapter
import Core
import Foundation
@testable import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport
import Transport

private let pictureFolder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"]

/// Claude's questions and plans as cards, to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter HubPictures
@MainActor @Suite(.serialized, .enabled(if: pictureFolder != nil))
struct AskHubPictures {
    enum Kind: String, CaseIterable, Sendable {
        case one, several, second = "2-of-3", last = "3-of-3", long, scrolled, other = "other-letters", russian, emoji, tones, chosen = "tones-chosen", plan, planAuto = "plan-always-auto", planBefore = "plan-as-before", planUnknown = "plan-unknown", longPlan = "plan-long", planRead = "plan-long-read", russianPlan = "plan-russian", lastMinute = "last-minute", timeIsUp = "time-is-up", planTimeIsUp = "plan-time-is-up"

        /// How long the hook waits.
        var patience: Duration { self == .lastMinute ? .seconds(42) : .seconds(660) }
        var isOver: Bool { [.timeIsUp, .planTimeIsUp].contains(self) }

        var rule: PlanRule { self == .planAuto ? .always(.auto) : self == .planBefore ? .asBefore : .asked }

        /// Options to click before the picture, and "Next" by its name.
        var clicks: [String] {
            switch self {
            case .several: ["Unit tests", "Docs, with examples"]
            case .chosen: ["Warning", "Good"]
            case .second: ["Postgres", "Next", "Staging"]
            case .last: ["Postgres", "Next", "Staging", "Next"]
            default: []
            }
        }
    }

    private static let away = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    /// The way macOS is told to draw.
    enum Sight: String, CaseIterable, Sendable { case usual = "", contrast = "-contrast", withoutColour = "-without-colour" }

    @Test(arguments: Kind.allCases, Sight.allCases)
    func card(kind: Kind, sight: Sight) async throws {
        guard sight != .withoutColour || kind == .tones || kind == .chosen else { return }
        let clock = TestClock(), broker = RequestBroker(clock: clock), changes = ModuleChanges()
        let sessions = AgentsStore { changes.tell() }, requests = RequestStore(broker: broker) { changes.tell() }
        let hub = ModuleHub([.agents(sessions: sessions, requests: requests, changes: changes, isAnsweringOff: false, open: { _ in true }, run: { await requests.follow() })])
        let screen = Self.away
        let shell = NotchShell(signal: hub.signal, surroundings: Surroundings(screens: { [screen] }, pointer: { CGPoint(x: screen.frame.midX, y: screen.frame.midY) }, announce: { _ in }), onClose: {}) {
            AnyView(HubView(hub: hub, page: $0, dismiss: $1).environment(\._colorSchemeContrast, sight == .contrast ? .increased : .standard).environment(\._accessibilityDifferentiateWithoutColor, sight == .withoutColour))
        }
        shell.arrange()
        hub.start { shell.show($0) }
        defer { shell.surfaces.values.forEach { $0.remove() } }
        await sessions.follow(ListSource(lists: [[Session(
            id: SessionID(source: .claude, value: "s"), name: "Checkout tests", folder: URL(filePath: "/work/shop"), activity: .waiting, since: .now - 40, processID: 1
        )]]))
        requests.afterPlan = kind.rule
        let record = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jsonl")
        try Data((kind == .planUnknown ? "" : #"{"type":"user","permissionMode":"auto"}"#).utf8).write(to: record)
        defer { try? FileManager.default.removeItem(at: record) }
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/work/shop","transcript_path":"\#(record.path(percentEncoded: false))","tool_name":"\#(kind.tool)","tool_input":\#(kind.input)}"#
        let read = ClaudeDialect().read(Envelope(body: Data(json.utf8), labels: ["CLAUDE_CODE_ENTRYPOINT": "cli"]))!
        #expect(read.obstacle == nil)
        await broker.admit(IncomingRequest(id: RequestID(), request: read.request, obstacle: read.obstacle, patience: kind.patience, reply: FakeReply()))
        #expect(await eventually { requests.front != nil })
        try await Task.sleep(for: .milliseconds(1000))
        if kind.isOver { clock.advance(by: .seconds(600)) }
        let panel = try #require(shell.surfaces[screen.id]?.panel)
        for words in kind.clicks {
            let button = AccessibleTree(panel).elements.first {
                ($0.value(forKey: "accessibilityRole") as? String) == "AXButton" && ($0.value(forKey: "accessibilityLabel") as? String ?? "").hasPrefix(words)
            }
            try #require(button, "no button \(words)").perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            try await Task.sleep(for: .milliseconds(700))
        }
        if kind == .scrolled || kind == .planRead { panel.scrollToEnd() }
        try await Task.sleep(for: .milliseconds(500))
        let content = try #require(panel.contentView), bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        let name = "ask-\(kind.rawValue)\(sight.rawValue).png"
        try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: try #require(pictureFolder)).appending(path: name))
    }
}

private extension AskHubPictures.Kind {
    var tool: String { [.plan, .planAuto, .planBefore, .planUnknown, .longPlan, .planRead, .russianPlan, .planTimeIsUp].contains(self) ? "ExitPlanMode" : "AskUserQuestion" }

    var input: String {
        switch self {
        case .one, .lastMinute, .timeIsUp: questions([database])
        case .several: questions([extras])
        case .second, .last: questions([database, place, extras])
        case .long, .scrolled: questions([long])
        case .other: questions([ask("Куди викладати нову версію, коли тести пройдуть?", "Місце", [("Спочатку на перевірку", "Нова версія стане на dev, і її можна буде подивитися."), ("שרת", "בדיקה תחילה"), ("a\u{2212}b", "1–2 дні")])])
        case .russian: questions([ask("Как быть со старыми заказами — перенести все или только за год?", "Перенос", [("Все — с первого дня", "Займёт 2–3 часа; «корзины» без заказа не переносятся…"), ("Только за год", "Остальные останутся в архиве № 2 → их можно открыть, но не изменить."), ("Решить позже", "Пока ничего не трогать.")])])
        case .emoji: questions([ask("The old table is still there. What now?", "Clean-up", [("⚠️ Delete it", "There is no way back"), ("✅ Keep it", "It takes 2 GB"), ("👩‍💻 Ask the team 🇺🇦", "1️⃣ first, then decide")])])
        case .tones: questions([tones(several: false)])
        case .chosen: questions([tones(several: true)])
        case .russianPlan:
            plan("# Перенос магазина — новая оплата\n\n## Зачем\n\nСтарая хранит «корзину» в браузере, и заказ теряется, если закрыть вкладку…\n\n1. Добавить таблицу `orders_v2`\n2. Неделю писать в **обе** таблицы, а расхождения собирать в отчёт, который видно всей команде\n   - сверять суммы\n   - сверять адреса\n\n```sh\nmake migrate TABLE=orders_v2\n```\n\n⚠️ Ничего не удаляется.\n")
        case .plan, .planAuto, .planBefore, .planUnknown, .planTimeIsUp: plan("# Move the shop to the new checkout\n\n1. Add the table `orders_v2`\n2. Write to both tables for a week\n3. Switch reading over\n\nNothing is deleted.\n")
        case .longPlan, .planRead:
            plan("# Move the shop to the new checkout\n\n## Why\n\nThe old one keeps the cart in the browser, so an order is lost when the tab is closed. A row that is longer than the card goes on in the next one.\n\n" + (1...30).map { "\($0). Step \($0) of the move, with `code` and **weight**\($0 % 4 == 0 ? ", and with a reason that is so long that it goes on in a second line" : "")\n" }.joined() + "\n```swift\nlet cart = try Cart(from: store)\n    .checked()\n```\n" + "\n## Afterwards\n\n- Remove the old table\n")
        }
    }

    private var database: String {
        ask("Which database should the new service use?", "Database", [
            ("Postgres", "The one the other services have already. Backups are set up."), ("SQLite", "One file, nothing to run. No access from a second machine."), ("Decide later", "Start with files."),
        ])
    }

    private func tones(several: Bool) -> String {
        ask("The old table is still there. What now?", "Clean-up", [
            ("🛑 Delete it", "There is no way back"), ("⚠️ Empty it", "The rows are kept in a file for a week"), ("✅ Keep it", "It takes 2 GB"), ("ℹ️ Show me its size first", "Nothing is changed"), ("Decide later", "It stays as it is"),
        ], several: several)
    }

    private var place: String { ask("Where should it run first?", "Place", [("Staging", "Only the team sees it"), ("Production", "Behind a switch that is off")]) }

    private var extras: String {
        ask("What else should come with it?", "Extras", [("Unit tests", "For the rules of prices"), ("Docs, with examples", "A page in the handbook"), ("Metrics", "How often it fails")], several: true)
    }

    private var long: String {
        ask("The export takes four minutes with a year of orders, and the page gives up after one. Which way should I take to make it work for the largest shops as well?", "Export of orders", (1...4).map {
            ("Way \($0): do the work in the background and tell the person by letter when the file is there", String(repeating: "It takes a queue, a table for the state of each export and a page that shows it. ", count: 2 + $0))
        })
    }

    private func ask(_ text: String, _ topic: String, _ options: [(String, String)], several: Bool = false) -> String {
        let all = options.map { #"{"label":"\#($0.0)","description":"\#($0.1)"}"# }.joined(separator: ",")
        return #"{"question":"\#(text)","header":"\#(topic)","options":[\#(all)],"multiSelect":\#(several)}"#
    }

    private func questions(_ all: [String]) -> String { #"{"questions":[\#(all.joined(separator: ","))]}"# }

    private func plan(_ text: String) -> String {
        #"{"plan":"\#(text.replacingOccurrences(of: "\n", with: "\\n"))","planFilePath":"/Users/me/.claude/plans/move-the-shop.md"}"#
    }
}
