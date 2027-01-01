import Foundation
import PhoneWords
import SpokenWords
import SwiftUI

/// All that the shell is told: what stands beside the camera, and what it opens for by itself.
/// It does not know who says so.
public struct HubSignal: Equatable, Sendable {
    /// Names the overview in the top row.
    public var title: String
    /// `nil` while there is nothing worth a place beside the camera.
    public var glance: Glance?
    /// All that has come to be so, also what does not stand beside the camera.
    public var happenings: [Happening]
    /// A calm light around the closed surface for how something is, not for something that has happened: it never breathes, and anything that
    /// lasts goes before it.
    public var glow: Color?
    /// Set while something cannot wait: the hub opens for it by itself, on one display.
    public var attention: Attention?

    public init(title: String, glance: Glance? = nil, happenings: [Happening] = [], glow: Color? = nil, attention: Attention? = nil) {
        self.title = title
        self.glance = glance
        self.happenings = happenings
        self.glow = glow
        self.attention = attention
    }

    /// The most important thing that lasts.
    var lasting: Happening? { happenings.filter(\.weight.lasts).foremost }
    /// The closed surface has an edge and a calm light in this colour.
    var edge: Color? { lasting?.color ?? glow }
    /// The closed surface in words, for VoiceOver.
    var label: String { attention?.announcement ?? glance?.spoken ?? title }
    /// What the closed surface says in words now. A dot says none.
    var telling: Glance.Note? { attention == nil ? glance?.telling : nil }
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
    /// What it is about, in two or three words with its number. Shown where no camera takes the room, while there is no note.
    public let words: String?
    /// The same in words, for VoiceOver, with how many. One that names what the note does says its state too.
    public var label: String
    /// The line of words under the camera, or beside the symbol where there is none.
    public var note: Note?
    /// How far something is, as a line on that strip.
    public var progress: Progress?

    public struct Note: Equatable, Sendable {
        /// Another one for each event: what was told once is not told again. By it the module knows what a click on the words is about.
        public let id: String
        /// What it is about. Cut where it is too long.
        public let title: String
        /// How that stands, in a word. Never cut.
        public let state: String
        /// Of the state.
        public let color: Color
        /// As long as the glance has it. Else it is told for a moment.
        public let stays: Bool
        /// When it began to stand so, where it matters for how long it does: that is said behind the state, from the first minute on.
        public let since: Date?

        public init(id: String, title: String, state: String, color: Color, stays: Bool = false, since: Date? = nil) {
            (self.id, self.title, self.state, self.color, self.stays, self.since) = (id, title, state, color, stays, since)
        }

        func stateWords(at now: Date, locale: Locale = .current) -> String {
            [state, since?.lasted(until: now, locale: locale)].compactMap(\.self).joined(separator: " ")
        }

        /// About the widest that those become in the first day, so that the surface need not grow while they stand.
        var widestState: String { since.map { stateWords(at: $0 + 59 * 60) } ?? state }
    }

    public struct Progress: Equatable, Sendable {
        /// 0 to 1.
        public let share: Double
        public let color: Color
        /// What it is that goes on, and how far it is. Said for as long as it does, whenever there is nothing else to say.
        let note: Note

        public init(_ share: Double, _ color: Color, id: String, title: String) {
            (self.share, self.color) = (share, color)
            note = Note(id: id, title: title, state: "\(Int((share * 100).rounded(.down)))%", color: color, stays: true)
        }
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
    /// The words of the closed surface: what has happened or waits goes before what goes on.
    var telling: Note? { note ?? progress?.note }

    /// What the capsule says beside the symbol while it has no words to tell.
    var inCapsule: String? { words ?? text }

    /// What stands beside the camera. Not what the words below say already: 93 above "93% used".
    var besideCamera: String? { text.flatMap { telling?.state.hasPrefix($0) == true ? nil : $0 } }

    /// What, its state and how many, and nothing twice.
    var spoken: String {
        guard let note = telling, !label.contains(note.title) else { return label }
        return [note.title, note.state, label].joined(separator: ", ")
    }

    /// The id of each thing it has words for.
    public var notes: [String] { [note?.id, progress?.note.id].compactMap(\.self) }
}

/// Something that wants the user now. Its owner draws it; the shell opens for it and names it in the top row.
public struct Attention: Equatable, Sendable {
    public var id: UUID
    public var title: String
    /// Beside the title, on the other side of the camera.
    public var detail: String?
    /// Said by VoiceOver when it begins, so nothing private belongs here.
    public var announcement: String
    /// What the hub's own voice may say of it, `nil` where it says nothing.
    public var spoken: Spoken?
    /// What may be told of it on the phone, `nil` where nothing is.
    public let phone: PhoneFact?

    public init(id: UUID, title: String, detail: String? = nil, announcement: String, spoken: Spoken? = nil, phone: PhoneFact? = nil) {
        self.id = id
        self.title = title
        self.detail = detail
        self.announcement = announcement
        self.spoken = spoken
        self.phone = phone
    }
}
