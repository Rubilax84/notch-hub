@testable import Activities
@testable import ActivitiesFeature
import AgentLink
@testable import AgentsFeature
import AppKit
@testable import CodeFeature
@testable import CodeHosts
import Core
@testable import HubKit
import HubStyle
@testable import Limits
@testable import LimitsFeature
@testable import LinkFeature
import LoadCore
@testable import LoadFeature
@testable import NotchHub
@testable import NotchShell
import Quarantine
import QuarantineFeature
import SwiftUI
import Testing
import TestSupport
@testable import UpdateFeature

private let folder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"]

/// The closed notch and the capsule with the words of every module, to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter HubPictures
@MainActor @Suite("HubPictures, closed", .serialized, .enabled(if: folder != nil))
struct ClosedHubPictures {
    @Test(arguments: [false, true]) func closed(isContrast: Bool) async throws {
        let all = (await Self.modules() + Self.glances).map { ($0.0, HubSignal(title: "Hub", glance: $0.1, happenings: $0.2)) }
        let sheet = HStack(spacing: 0) {
            ForEach([Color(white: 0.96), Color(red: 0.13, green: 0.17, blue: 0.27)], id: \.self) { ground in
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(all, id: \.0) { name, signal in
                        HStack(alignment: .top, spacing: 14) {
                            Text(name).font(.system(size: 9)).foregroundStyle(.gray).frame(width: 90, alignment: .trailing)
                            surface(.notch(CGRect(x: 0, y: 0, width: 185, height: 32)), signal, isContrast).frame(width: 262, height: 60, alignment: .top)
                            surface(.capsule(below: .zero), signal, isContrast).frame(width: 260, height: 30, alignment: .topLeading)
                        }
                    }
                }
                .padding(16)
                .background(ground)
            }
        }
        let view = NSHostingView(rootView: sheet.fixedSize())
        view.frame.size = view.fittingSize
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: view.frame.size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.frame.width * 2), pixelsHigh: Int(view.frame.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = view.frame.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(try #require(folder))/words\(isContrast ? "-contrast" : "").png"))
    }

    private func surface(_ surface: Surface, _ signal: HubSignal, _ isContrast: Bool) -> some View {
        let model = SurfaceModel(signal: signal, surface: surface, place: DisplayPlace(Screen(id: 9, frame: .zero)))
        let touch = SurfaceTouch(hover: { _ in }, click: {}, words: WordsTouch(hover: { _ in }, click: {}))
        return SurfaceView(model: model, commands: [], touch: touch) { _ in EmptyView() }.environment(\._colorSchemeContrast, isContrast ? .increased : .standard)
    }

    /// Those whose words come only from a module that runs.
    private static func modules() async -> [(String, Glance?, [Happening])] {
        struct Linker: AgentLinker {
            func logins() async -> [AgentLogin] { [AgentLogin(id: "usual", name: nil, isLinked: false, isOutdated: false)] }
            func absence() -> AgentAbsence { .missing }
            func link(_ id: String) async -> Bool { true }
            func unlink(_ id: String) async -> Bool { true }
        }
        struct Door: ClientDoor {
            func serve(_ answer: @escaping @Sendable (Client, ClientMessage) async -> ClientReply) async {
                _ = await answer(.named("shop-backup")!, .show(Activity(id: "1", title: "Backup")!, lifetime: .seconds(60)))
                try? await Task.sleep(for: .seconds(60))
            }
        }
        final class Choices: ClientChoices {
            func isAllowed(_ client: Client) -> Bool? { nil }
            func set(_ client: Client, isAllowed: Bool) {}
        }
        func envai(_ kind: HubPictures.Kind) -> HubModule {
            .quarantine(QuarantineStore(keeper: DrawnKeeper(kind)) {}, starts: StartStore(keeper: DrawnGate(isAsking: kind == .stopped)) {}, changes: ModuleChanges()) { _ in }
        }
        var all: [(String, Glance?, [Happening])] = []
        for (name, module) in [
            ("quarantine", envai(.moved)), ("trust", envai(.stopped)), ("new program", HubModule.activities(ActivityStore(door: Door(), choices: Choices()) {}, changes: ModuleChanges())),
            ("connect", .link(LinkStore(Linker()), .claude, isWanted: { true }, isRefused: { false }) {}),
        ] {
            let run = Task { await module.run() }
            #expect(await eventually { module.glance() != nil }, "\(name)")
            all.append((name, module.glance(), module.happenings()))
            run.cancel()
        }
        return all
    }

    private static var glances: [(String, Glance?, [Happening])] {
        func sessions(_ rows: (String, Session.Activity)...) -> (Glance?, [Happening]) {
            let rows = rows.enumerated().map { place, row in
                SessionRow(session: Session(id: SessionID(source: .test, value: "\(place)"), name: row.0, folder: URL(filePath: "/work/shop"), activity: row.1, since: .now - 250, processID: 1), finished: FinishedTurn(ended: .now, isNews: true))
            }
            return (Glance(rows: rows), rows.compactMap(\.happening))
        }
        func stopped(_ name: String, beside others: SessionRow...) -> (Glance?, [Happening]) {
            let session = Session(id: SessionID(source: .test, value: "x"), name: name, folder: URL(filePath: "/work/shop"), activity: .idle, since: .now, processID: 1)
            let rows = [SessionRow(session: session, finished: FinishedTurn(ended: .now, isNews: true, cause: .tooManyRequests))] + others
            return (Glance(rows: rows), rows.compactMap(\.happening))
        }
        func program(_ title: String, _ state: Activity.State, _ progress: Double? = nil) -> (Glance?, [Happening]) {
            var board = ActivityBoard()
            board.show(Activity(id: "1", title: title, state: state, progress: progress, symbol: "hammer.fill")!, of: .named("shop")!, for: .seconds(60), at: .now)
            return (board.entries.first.map { Glance($0) }, board.entries.compactMap(Happening.init))
        }
        func code(_ title: String, isAsked: Bool = false, isBranch: Bool = false, count: Int = 1) -> (Glance?, [Happening]) {
            let items = (0..<count).map { number in
                CodeItem(
                    id: .init(host: "GitHub", project: "acme/shop", name: "#\(number)"), title: title, link: nil, commit: "c", changed: .now, build: isAsked ? nil : CodeBuild(.failed, since: .now),
                    request: isBranch ? nil : CodeRequest(role: isAsked ? .reviewer : .author, isDraft: false, standing: .open)
                )
            }
            var tidings = CodeTidings()
            tidings.hear(items, of: items, isOld: false)
            return (Glance(CodeList(items.map { CodeRow($0, at: .now) }), tidings), isAsked ? [] : [Happening("x", .failure, Palette.red)])
        }
        func limit(_ percent: Double) -> (Glance?, [Happening]) {
            let warning = LimitWarning(owner: LimitOwner(agent: "Claude", profile: "work"), window: LimitWindow(minutes: 300, percent: percent, resets: .now + 7000)!)
            return (Glance(warning), [Happening(warning)])
        }
        var after = program("Export for the shop", .failed)
        after.0?.note = nil // five seconds later
        after.0?.progress = nil
        let all: [(String, (Glance?, [Happening]))] = [
            ("waits", sessions(("Checkout tests", .waiting), ("New homepage", .working))), ("done", sessions(("Slow query on the orders page of the shop", .idle))), ("stopped", stopped("Slow query on the orders page of the shop")),
            ("at work", sessions(("New homepage", .working), ("Icons", .working))),
            ("Russian", sessions(("Переписать страницу заказов магазина", .waiting))), ("German", sessions(("Rechnungsadressenüberprüfung", .waiting))),
            ("to fix", code("Pay by card in two steps", count: 2)), ("build", code("main", isBranch: true)), ("review", code("Larger pictures on the first page", isAsked: true, count: 12)),
            ("limit", limit(93)), ("used up", limit(100)),
            ("heat", (Glance(Strain.heat), [Happening(Strain.heat)])), ("memory", (Glance(Strain.memory), [])), ("work", (Glance(Strain.work), [])),
            ("progress", program("Export for the shop", .working, 0.42)), ("program failed", program("Tests of the shop", .failed)), ("later", after), ("program waits", program("Paper is empty", .waiting, 0.8)),
            ("version", (Glance(update: "0.8.0"), [])),
        ]
        return all.map { ($0, $1.0, $1.1) }
    }
}
