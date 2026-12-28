import Foundation
import SwiftUI

/// All that the shell is told: what stands beside the camera, and what it opens for by itself.
/// It does not know who says so.
public struct HubSignal: Equatable, Sendable {
    /// Names the overview in the top row.
    public var title: String
    /// `nil` while there is nothing worth a place beside the camera.
    public var glance: Glance?
    /// Set while something cannot wait: the hub opens for it by itself, on one display.
    public var attention: Attention?

    public init(title: String, glance: Glance? = nil, attention: Attention? = nil) {
        self.title = title
        self.glance = glance
        self.attention = attention
    }

    /// The closed surface in words, for VoiceOver.
    var label: String { attention?.announcement ?? glance?.label ?? title }
}

/// One symbol and a few characters, one on each side of the camera.
public struct Glance: Equatable, Sendable {
    /// How much it matters, the least first. Of several glances the shell is given the one that matters most.
    public enum Urgency: Int, Comparable, CaseIterable, Sendable {
        /// Something is over, and has not been looked at.
        case news
        /// Something is going on.
        case ongoing
        /// Something is about to go wrong.
        case warning
        /// Something waits for the user.
        case waiting

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public var urgency: Urgency
    public var symbol: String
    public var color: Color
    /// Three characters at most have room.
    public var text: String?
    /// What it is about, in two or three words with its number. Shown where no camera takes the room.
    public let words: String?
    /// The same in words, for VoiceOver.
    public var label: String
    /// A line of words on the strip under the camera.
    public var note: Note?
    /// How far something is, as a line on that strip.
    public var progress: Progress?

    public struct Note: Equatable, Sendable {
        /// Another one for each event: what was told once is not told again.
        public let id: String
        public let title: String
        /// At the other end, and cut first.
        public let detail: String?
        /// As long as the glance has it. Else it is told for a moment.
        public let stays: Bool

        public init(id: String, title: String, detail: String? = nil, stays: Bool = false) { (self.id, self.title, self.detail, self.stays) = (id, title, detail, stays) }
    }

    public struct Progress: Equatable, Sendable {
        /// 0 to 1.
        public let share: Double
        public let color: Color

        public init(_ share: Double, _ color: Color) { (self.share, self.color) = (share, color) }
    }

    public init(urgency: Urgency, symbol: String, color: Color, text: String? = nil, words: String? = nil, label: String, note: Note? = nil, progress: Progress? = nil) {
        self.urgency = urgency
        self.symbol = symbol
        self.color = color
        self.text = text
        self.words = words
        self.label = label
        self.note = note
        self.progress = progress
    }
}

extension Glance {
    /// What the capsule says beside the symbol.
    var inCapsule: String? { words ?? text }
}

/// Something that wants the user now. Its owner draws it; the shell opens for it and names it in the top row.
public struct Attention: Equatable, Sendable {
    public var id: UUID
    public var title: String
    /// Beside the title, on the other side of the camera.
    public var detail: String?
    /// Spoken aloud when it begins, so nothing private belongs here.
    public var announcement: String

    public init(id: UUID, title: String, detail: String? = nil, announcement: String) {
        self.id = id
        self.title = title
        self.detail = detail
        self.announcement = announcement
    }
}
