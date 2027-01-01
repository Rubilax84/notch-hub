/// What may be told on the phone of something that has come to be so. The module that tells of the thing makes it, for it alone knows what is so.
///
/// Facts and no sentence: the words are the relay's. Of what somebody else has written it gives away the name of a project alone, and that is a `PhoneName`.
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

    /// `folder` is where it works. Nobody gets it from here, only what may be told of it.
    public init(_ agent: Agent, _ matter: Matter, in folder: String? = nil) { (self.agent, self.matter, self.folder) = (agent, matter, folder) }

    /// Found out when it is to be told: facts are made with each change in the hub, and most are never told.
    public var project: PhoneName? { folder.flatMap(PhoneName.init(projectIn:)) }

    /// For whoever wants no names sent.
    public var withoutName: PhoneFact { PhoneFact(agent, matter) }
}
