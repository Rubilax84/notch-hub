import Transport

/// How starting the engine went, and so how the app goes on.
enum AnsweringStart: Equatable {
    case on
    /// The app works, without answering.
    case off
    /// Another copy of the app is there already: this one is not needed.
    case notNeeded

    init(_ start: () throws -> Void) {
        do {
            try start()
            self = .on
        } catch SocketFolder.Failure.inUse {
            self = .notNeeded
        } catch {
            self = .off
        }
    }
}
