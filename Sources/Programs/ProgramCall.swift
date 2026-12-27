import Foundation

/// A program that is asked something and given a time to answer.
///
/// It works in an empty folder of its own, which is gone afterwards. When its time is up, when it has answered or when the
/// question is cancelled, it is ended together with all that it has started. What it complains of is not read: it could be private.
public struct ProgramCall: Sendable {
    /// More than this is no answer.
    static let mostPrinted = 1_048_576

    let program: URL
    let arguments: [String]
    let environment: [String: String]
    let input: Data?
    let limit: Duration
    let isAnswered: (@Sendable (Data) -> Bool)?

    /// `input` is said to it at once, and nothing after that; without it there is nothing to read for the program.
    /// `isAnswered` is for one that does not end by itself: it is shown all that was printed so far.
    public init(
        _ program: URL, _ arguments: [String], environment: [String: String], input: Data? = nil, within limit: Duration,
        until isAnswered: (@Sendable (Data) -> Bool)? = nil
    ) {
        self.program = program
        self.arguments = arguments
        self.environment = environment
        self.input = input
        self.limit = limit
        self.isAnswered = isAnswered
    }

    /// What a program has printed by its end.
    public struct Outcome: Equatable, Sendable {
        public let printed: Data
        /// 0 when all was well, `nil` when it was killed.
        public let code: Int32?
    }

    /// What it printed, or `nil` when it could not be started, failed, was too slow or said too much.
    public func answer() async -> Data? { await outcome().flatMap { $0.code == 0 ? $0.printed : nil } }

    /// The same for a program that prints what matters also when it fails.
    public func outcome() async -> Outcome? {
        guard let events = ProgramEvents() else { return nil }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                Self.waiting.async { continuation.resume(returning: talk(events)) }
            }
        } onCancel: {
            events.stop()
        }
    }

    /// A program is waited for on a thread of its own, not on one of those that all tasks share.
    private static let waiting = DispatchQueue(label: "NotchHub.ProgramCall", qos: .utility, attributes: .concurrent)

    private func talk(_ events: ProgramEvents) -> Outcome? {
        let folder = FileManager.default.temporaryDirectory.appending(path: "notch-hub-\(UUID().uuidString)", directoryHint: .isDirectory)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])) != nil
        else { return nil }
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let child = ChildGroup(program, arguments, environment: environment, folder: folder, input: input) else { return nil }
        defer { child.end() }

        let deadline = ContinuousClock.now + limit
        events.watch(child)
        while true {
            let event = events.next(until: deadline)
            guard event == .printed || event == .ended else { return nil }
            child.read(atMost: Self.mostPrinted + 1)
            if child.printed.count > Self.mostPrinted { return nil }
            if isAnswered?(child.printed) == true { return Outcome(printed: child.printed, code: 0) }
            if event == .ended { return isAnswered == nil ? Outcome(printed: child.printed, status: child.end()) : nil }
        }
    }
}

private extension ProgramCall.Outcome {
    /// `status` as `waitpid` gives it: a signal in the lower bits, or what the program ended with above them.
    init(printed: Data, status: Int32) { self.init(printed: printed, code: status & 0x7f == 0 ? (status >> 8) & 0xff : nil) }
}
