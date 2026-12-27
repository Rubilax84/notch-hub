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
        #expect(Contrast.least(Palette.yellow, on: .warning) >= Contrast.enough)
        #expect(Contrast.least(Palette.rose, on: .failure) >= Contrast.enough, "\(Contrast.least(Palette.rose, on: .failure))")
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

    @Test func slidesByWhatTheNewestPointHasAdded() {
        #expect(Wave.step(of: []) == 0 && Wave.step(of: [line((0, 1), (0.3, 1)), line((1, 1))]) == 0)
        #expect(Wave.step(of: [line((0.5, 1), (0.75, 1), (1, 1))]) == 0.25)
    }
}

@MainActor
struct NameLineTests {
    /// How far to the right something is drawn, in a line 200 wide.
    private func ink(_ name: String, in place: String?) throws -> Int {
        let renderer = ImageRenderer(content: NameLine(name, in: place, size: 13).frame(width: 200, alignment: .leading).foregroundStyle(.white).environment(\.colorScheme, .dark))
        let picture = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        return try #require((0..<picture.pixelsWide).last { x in (0..<picture.pixelsHigh).contains { (picture.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.3 } })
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
}
