/// What may be told on the phone of something that has come to be so. The module that tells of the thing makes it, for it alone knows what is so.
///
/// Facts and no sentence: the words are the relay's. Of what somebody else has written it gives away three things alone: the name of the session,
/// a `SessionName`, that of the project, a `PhoneName`, and what is asked, an `AskedQuestion`.
/// The raw values are what the relay knows: relay/src/event.ts.
public struct PhoneFact: Equatable, Sendable {
    public enum Agent: String, CaseIterable, Sendable { case claude, codex, antigravity }
    /// What it waits with.
    public enum What: String, CaseIterable, Sendable { case command, edit, read, web, tool, question, plan }
    /// Why it has stopped.
    public enum Why: String, CaseIterable, Sendable { case limit, billing, signIn }

    /// How it is with an agent.
    public enum Matter: Equatable, Sendable {
        /// `nil` where all that is known is that it waits.
        case waits(What?)
        case failed(Why?)
        /// The user wants to see that it works.
        case test
    }

    /// What it is of. Of a build and of a review nobody is named, so no agent can stand beside them.
    public enum Thing: Equatable, Sendable {
        case agent(Agent, Matter)
        /// It has failed.
        case build
        /// The user is asked for it.
        case review
        /// envai has stopped it. `nil` for an agent that the relay has no name for.
        case start(Agent?)
    }

    public let thing: Thing
    private let folder: String?
    private let title: String?
    private let question: String?

    /// `folder` is where it works, and `title` what the session is called in the list, `nil` for one without a name of its own. `question` is what it
    /// asks. Nobody gets them from here, only what may be told of them.
    public init(_ agent: Agent, _ matter: Matter, in folder: String? = nil, titled title: String? = nil, asking question: String? = nil) {
        self.init(.agent(agent, matter), folder, title, question)
    }

    /// `project` is a path as its host has it, or a folder: its last part is the name.
    public static func build(in project: String?) -> PhoneFact { PhoneFact(.build, project, nil) }
    public static func review(in project: String?) -> PhoneFact { PhoneFact(.review, project, nil) }
    public static func start(of agent: Agent?, in folder: String?) -> PhoneFact { PhoneFact(.start(agent), folder, nil) }

    private init(_ thing: Thing, _ folder: String?, _ title: String?, _ question: String? = nil) {
        (self.thing, self.folder, self.title, self.question) = (thing, folder, title, question)
    }

    /// These are found out when it is to be told: facts are made with each change in the hub, and most are never told.
    public var session: SessionName? { title.flatMap(SessionName.init(shown:)) }
    public var project: PhoneName? { folder.flatMap(PhoneName.init(projectIn:)) }

    /// Only what waits with a question asks one.
    public var asked: AskedQuestion? { if case .agent(_, .waits(.question)) = thing { question.flatMap(AskedQuestion.init(shown:)) } else { nil } }

    /// With that alone that the user wants sent.
    public func telling(session: Bool, project: Bool, question isAsked: Bool) -> PhoneFact {
        PhoneFact(thing, project ? folder : nil, session ? title : nil, isAsked ? question : nil)
    }

    /// The same of a session that is called as the first of `facts` tells that knows it: a session gets its name, and another one, while it waits.
    public func titled(asIn facts: [PhoneFact]) -> PhoneFact { PhoneFact(thing, folder, facts.lazy.compactMap(\.title).first ?? title, question) }
}

/// By its kind alone: what a user or an agent has written gets into no log and no error this way.
extension PhoneFact: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "\(thing)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["thing": thing]) }
}
