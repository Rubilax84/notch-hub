/// What may be told on the phone of something that has come to be so. The module that tells of the thing makes it, for it alone knows what is so.
///
/// Facts and no sentence: the words are the relay's. Of what somebody else has written it gives away two names alone: of the session, a `SessionName`,
/// and of the project, a `PhoneName`.
/// The raw values are what the relay knows: relay/src/event.ts.
public struct PhoneFact: Equatable, Sendable {
    public enum Agent: String, CaseIterable, Sendable { case claude, codex, antigravity }
    /// What it waits with.
    public enum What: String, CaseIterable, Sendable { case command, edit, read, web, tool, question, plan }
    /// Why it has stopped.
    public enum Why: String, CaseIterable, Sendable { case limit, billing, signIn }

    public enum Matter: Equatable, Sendable {
        /// `nil` where all that is known is that it waits.
        case waits(What?)
        case failed(Why?)
        /// The user wants to see that it works.
        case test
    }

    public let agent: Agent
    public let matter: Matter
    private let folder: String?
    private let title: String?

    /// `folder` is where it works, and `title` what the session is called in the list, `nil` for one without a name of its own. Nobody gets them from
    /// here, only what may be told of them.
    public init(_ agent: Agent, _ matter: Matter, in folder: String? = nil, titled title: String? = nil) {
        (self.agent, self.matter, self.folder, self.title) = (agent, matter, folder, title)
    }

    /// Both names are found out when it is to be told: facts are made with each change in the hub, and most are never told.
    public var session: SessionName? { title.flatMap(SessionName.init(shown:)) }
    public var project: PhoneName? { folder.flatMap(PhoneName.init(projectIn:)) }

    /// With the names alone that the user wants sent.
    public func naming(session: Bool, project: Bool) -> PhoneFact { PhoneFact(agent, matter, in: project ? folder : nil, titled: session ? title : nil) }

    /// The same of a session that is called as the first of `facts` tells that knows it: a session gets its name, and another one, while it waits.
    public func titled(asIn facts: [PhoneFact]) -> PhoneFact { PhoneFact(agent, matter, in: folder, titled: facts.lazy.compactMap(\.title).first ?? title) }
}
