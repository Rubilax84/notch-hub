import Foundation

/// A process of an agent on a server that has its sessions in files it holds open.
public struct RemoteProcess: Equatable, Sendable {
    public let id: Int32
    /// It was started in a terminal, or in something that acts as one.
    public let hasTerminal: Bool
    /// Whoever started it is gone or never was there.
    public let isOnItsOwn: Bool
    /// By the clock there. `nil` when that system does not tell.
    public let started: Date?

    public init(id: Int32, hasTerminal: Bool, isOnItsOwn: Bool, started: Date?) {
        self.id = id
        self.hasTerminal = hasTerminal
        self.isOnItsOwn = isOnItsOwn
        self.started = started
    }
}

/// What the helper has picked out of the file of one session. The file itself, with all that was said, stays there.
public struct HeldSession: Equatable, Sendable {
    /// The process that has it open.
    public let holder: Int32
    public let isWorking: Bool
    /// A few fields as JSON. Empty where nothing could be made out.
    public let contents: Data

    public init(holder: Int32, isWorking: Bool, contents: Data) {
        self.holder = holder
        self.isWorking = isWorking
        self.contents = contents
    }
}

/// All of them on a server, as they were told at one moment.
public struct HeldSessionList: Equatable, Sendable {
    private static let most = 200

    public let processes: [RemoteProcess]
    public let sessions: [HeldSession]
    /// By how many seconds the clock of this Mac is ahead of that of the server, with the way of the message.
    public let lag: Double
    /// When it was made, by the clock there.
    public let made: Date

    public init(_ processes: [RemoteProcess], _ sessions: [HeldSession], lag: Double = 0, made: Date = .distantFuture) {
        self.processes = processes
        self.sessions = sessions
        self.lag = lag
        self.made = made
    }

    /// `now` is the time here. `nil` when it is not to the last byte what the helper sends.
    init?(reading payload: Data, at now: Date) {
        var rest = payload, processes: [RemoteProcess] = [], sessions: [HeldSession] = []
        guard let lag = rest.takeLag(at: now), let count = rest.takeNumber(UInt16.self), count <= Self.most else { return nil }
        for _ in 0..<count {
            guard let process = rest.takeProcess() else { return nil }
            processes.append(process)
        }
        while !rest.isEmpty {
            guard sessions.count < Self.most, let session = rest.takeHeldSession() else { return nil }
            sessions.append(session)
        }
        self.init(processes, sessions, lag: lag, made: now - lag)
    }
}

private extension Data {
    mutating func takeProcess() -> RemoteProcess? {
        guard let id = takeNumber(UInt32.self).flatMap(Int32.init(exactly:)), let flags = takeNumber(UInt8.self), let started = takeNumber(UInt64.self)
        else { return nil }
        return RemoteProcess(
            id: id, hasTerminal: flags & 1 != 0, isOnItsOwn: flags & 2 != 0, started: started == 0 ? nil : Date(timeIntervalSince1970: Double(started) / 1000)
        )
    }

    mutating func takeHeldSession() -> HeldSession? {
        guard let holder = takeNumber(UInt32.self).flatMap(Int32.init(exactly:)), let flags = takeNumber(UInt8.self), let size = takeNumber(UInt32.self),
              let contents = take(Int(size))
        else { return nil }
        return HeldSession(holder: holder, isWorking: flags & 1 != 0, contents: Data(contents))
    }
}
