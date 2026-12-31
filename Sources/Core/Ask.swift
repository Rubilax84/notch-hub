/// What an agent wants of the user.
public enum Ask: Equatable, Sendable {
    /// Leave to use a tool. Together the parts are all that will run, the first is the main one. Empty when it cannot be shown in full.
    case leave([PermissionRequest.Part])
    /// An option of each.
    case questions([Question])
    /// A yes to what it is going to do.
    case plan(Plan)

    var isLeave: Bool { if case .leave = self { true } else { false } }
}

/// A question with the options there are. Every text is as it is to be shown: an option is named by its place, never by its words.
public struct Question: Equatable, Sendable {
    public struct Option: Equatable, Sendable {
        /// What the asker says of an option beside its words. Never made up here.
        public enum Tone: CaseIterable, Sendable { case refusal, warning, approval, information }

        public let label: String
        public let detail: String
        public let tone: Tone?

        public init(label: String, detail: String, tone: Tone? = nil) {
            self.label = label
            self.detail = detail
            self.tone = tone
        }
    }

    /// What it is about, in a word or two.
    public let topic: String
    public let text: String
    public let options: [Option]
    /// More than one of them may be chosen.
    public let takesSeveral: Bool

    public init(topic: String, text: String, options: [Option], takesSeveral: Bool) {
        self.topic = topic
        self.text = text
        self.options = options
        self.takesSeveral = takesSeveral
    }
}

public struct Plan: Equatable, Sendable {
    public let text: String
    /// Where the agent keeps it.
    public let file: String
    /// How the agent worked before it planned. `nil` where nobody can tell, or in a way that is not offered here.
    public let before: WorkMode?

    public init(text: String, file: String, before: WorkMode? = nil) {
        self.text = text
        self.file = file
        self.before = before
    }
}

/// How an agent goes on once its plan is approved. The names are Claude's own.
public enum WorkMode: CaseIterable, Sendable {
    /// It asks before each edit.
    case manual
    /// It goes on by itself, and asks where its own check stops it.
    case auto
    /// It edits files by itself, and asks before most else.
    case acceptEdits

    /// Between these the user chooses. The other is only gone back to.
    public static let offered: [WorkMode] = [.manual, .auto]
}
