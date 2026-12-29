@testable import HubStyle
import SwiftUI
import Testing
import TestSupport

@MainActor
struct PaletteTests {
    /// The tints that say something of their own. Each module measures those it makes itself.
    @Test(arguments: [("waiting", Tint.waiting), ("warning", .warning), ("failure", .failure)])
    func wordsCanBeReadOnEveryTile(name: String, tint: Tint) {
        #expect(Contrast.least(.white, on: tint) >= Contrast.enough, "\(name)")
        #expect(Contrast.leastQuiet(on: tint) >= Contrast.enough, "\(name): \(Contrast.leastQuiet(on: tint))")
    }

    @Test func theColourOfAnAlarmCanBeReadOnItsTile() {
        for words in [Color.white, Palette.orange, Palette.yellow, Palette.rose, Palette.green, Palette.sky, Palette.lilac, Palette.cyan] {
            #expect(Contrast.leastOnCapsule(words) >= Contrast.enough, "\(words): \(Contrast.leastOnCapsule(words))")
        }
        #expect(Contrast.least(Palette.yellow, on: .warning) >= Contrast.enough)
        #expect(Contrast.least(Palette.rose, on: .failure) >= Contrast.enough, "\(Contrast.least(Palette.rose, on: .failure))")
    }

    /// A button with several lines has quiet ones among them. The other is an option that is marked.
    @Test(arguments: [(Color.white, ButtonSurface<Capsule>.rest), (Palette.orange, 0.2)])
    func quietWordsCanBeReadOnAButton(color: Color, strength: Double) {
        #expect(Contrast.leastQuiet(on: Tint(color, color, strength: strength)) >= Contrast.enough)
    }

    /// An option of a question that has a colour of its own, also under a press.
    @Test(arguments: [Palette.red, Palette.yellow, Palette.green, Palette.blue])
    func quietWordsCanBeReadOnAColouredButton(color: Color) {
        for strength in ButtonSurface<Capsule>.colored { #expect(Contrast.leastQuiet(on: Tint(color, color, strength: strength)) >= Contrast.enough, "\(strength): \(Contrast.leastQuiet(on: Tint(color, color, strength: strength)))") }
    }

    @Test func aTintIsNeverTooStrongForWords() {
        #expect(Tint(.blue, .red, strength: 3).strength == Tint.strongest && Tint(.blue, .red, strength: -1).strength == 0)
        #expect(Tint(.blue, .red, strength: 0.2).strength == 0.2)
    }

    @Test func quietWordsAreLouderWithMoreContrast() {
        var environment = EnvironmentValues()
        let usual = QuietStyle().resolve(in: environment)
        environment._colorSchemeContrast = .increased
        #expect(usual == .white.opacity(0.75) && QuietStyle().resolve(in: environment) == .white.opacity(0.92))
    }

    @Test func aColourIsWhatItsNumberSays() {
        let color = Color(hex: 0xFF8000).resolve(in: EnvironmentValues())
        #expect(color.red == 1 && abs(color.green - 128.0 / 255) < 0.001 && color.blue == 0)
    }
}

struct GaugeTests {
    @Test func aRingIsNeverWithoutABeginningNorLongerThanItself() {
        #expect([-1, 0, 0.5, 1, 1.7].map(Ring.length) == [0.012, 0.012, 0.5, 1, 1])
    }

    @Test func aBarIsRoundOrNotThere() {
        let size = CGSize(width: 100, height: 5)
        #expect([-1, 0, 0.01, 0.5, 1, 2].map { Bar.length(of: $0, in: size) } == [0, 0, 5, 50, 100, 100])
    }
}

struct WaveTests {
    private let rect = CGRect(x: 10, y: 0, width: 100, height: 20)
    private func line(_ points: (Double, Double)...) -> [Wave.Point] { points.map { Wave.Point(place: $0, value: $1) } }

    @Test func theGridCutsTheGraphIntoEqualPartsAndGoesOnAboveAndBelow() {
        let rect = CGRect(x: 0, y: 40, width: 120, height: 40)
        func lines(_ shape: GridShape) -> [CGRect] {
            var lines: [CGRect] = [], from = CGPoint.zero
            shape.path(in: rect).forEach { element in
                switch element {
                case .move(let point): from = point
                case .line(let to): lines.append(CGRect(x: from.x, y: from.y, width: to.x - from.x, height: to.y - from.y))
                default: Issue.record("nothing else is drawn")
                }
            }
            return lines
        }
        let all = lines(GridShape(columns: 4, rows: 2, above: 25, below: 10))
        #expect(all.filter { $0.width == 0 }.map(\.minX) == [30, 60, 90] && all.filter { $0.width == 0 }.allSatisfy { $0.minY == 15 && $0.maxY == 90 })
        #expect(all.filter { $0.width > 0 }.map(\.minY) == [80, 60, 40, 20] && all.filter { $0.width > 0 }.allSatisfy { $0.width == 120 })
        #expect(lines(GridShape(columns: 0, rows: 2, above: 0, below: 0)).isEmpty && lines(GridShape(columns: 1, rows: 0, above: 0, below: 0)).isEmpty)
        #expect(lines(GridShape(columns: 1, rows: 1, above: 0, below: 0)).count == 2)
    }

    @Test func staysInItsFrame() {
        let line = line((0, 0), (0.5, 1.4), (1, -0.5))
        #expect(WaveShape(lines: [line], isFilled: false).path(in: rect).boundingRect == rect)
        let filled = WaveShape(lines: [line], isFilled: true).path(in: rect)
        #expect(filled.boundingRect == rect && filled.contains(CGPoint(x: 60, y: 19)) && !filled.contains(CGPoint(x: 12, y: 1)))
    }

    @Test func theCurveNeverGoesBeyondItsPoints() {
        let line = line((0, 0.2), (0.4, 0.9), (0.5, 0.85), (0.55, 0.1), (1, 0.2)), box = WaveShape(lines: [line], isFilled: false).path(in: rect).boundingRect
        #expect(abs(box.minY - 2) < 0.001 && abs(box.maxY - 18) < 0.001, "\(box)")
    }

    /// The first point after a pause: drawn with round ends, so that it is there.
    @Test func aPointAloneIsADot() {
        let path = WaveShape(lines: [line((0.5, 0.5))], isFilled: false).path(in: rect)
        let dot = path.strokedPath(StrokeStyle(lineWidth: 4, lineCap: .round)).boundingRect
        #expect(abs(dot.width - 4) < 0.1 && abs(dot.midX - rect.midX) < 0.1 && abs(dot.midY - rect.midY) < 0.1, "\(dot)")
    }

    @Test func aGapIsNotBridged() {
        let path = WaveShape(lines: [line((0, 0.5), (0.2, 0.5)), line((0.6, 0.5), (1, 0.5))], isFilled: true).path(in: rect)
        #expect(path.contains(CGPoint(x: 20, y: 15)) && !path.contains(CGPoint(x: 50, y: 15)) && path.contains(CGPoint(x: 90, y: 15)))
    }

    @Test func nothingAndASinglePointAreDrawnAsWhatTheyAre() {
        #expect(WaveShape(lines: [], isFilled: true).path(in: rect).isEmpty && WaveShape(lines: [[]], isFilled: false).path(in: rect).isEmpty)
        let dot = WaveShape(lines: [line((0.5, 0.5))], isFilled: false).path(in: rect)
        #expect(!dot.isEmpty && dot.currentPoint == CGPoint(x: 60, y: 10))
    }
}

@MainActor
struct NameLineTests {
    /// How far to the right something is drawn, in a line 200 wide.
    private func ink(_ name: String, in place: String?, on whose: String? = nil) throws -> Int {
        let picture = try picture(name, in: place, on: whose)
        return try #require((0..<picture.pixelsWide).last { x in (0..<picture.pixelsHigh).contains { (picture.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.3 } })
    }

    private func picture(_ name: String, in place: String?, on whose: String?) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: NameLine(name, in: place, on: whose, size: 13).frame(width: 200, alignment: .leading).foregroundStyle(.white).environment(\.colorScheme, .dark))
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    @Test func aLongPlaceIsCutAndNotLost() throws {
        let name = try ink("Checkout", in: nil)
        let short = try ink("Checkout", in: "shop"), long = try ink("Checkout", in: String(repeating: "a-long-project-", count: 6))
        #expect(name < short && short < long && long > 170)
    }

    @Test func aPlaceWithoutRoomIsLeftOut() throws {
        let name = "A name that takes nearly all of it"
        #expect(try ink(name, in: "a-project-with-a-name") == ink(name, in: nil))
    }

    /// Whatever there is no room for, where it runs is said.
    @Test func whatItIsOnIsNeverLeftOut() throws {
        let long = String(repeating: "a-long-name-", count: 6)
        #expect(try ink("Checkout", in: "shop", on: "dev-vm") > ink("Checkout", in: "shop"))
        for (name, place) in [("Checkout", long), (long, "shop"), (long, long)] {
            let pictures = try ["dev-vm", "dev-wm"].map { try picture(name, in: place, on: $0).tiffRepresentation }
            #expect(pictures[0] != pictures[1], "its last letters are seen: \(name.prefix(12)), \(place.prefix(12))")
        }
    }
}
