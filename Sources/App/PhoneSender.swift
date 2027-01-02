import Foundation
import Observation
import PhoneRelay
import PhoneWords

/// Sends to the connected chat, and knows what became of the last message.
@MainActor @Observable
final class PhoneSender {
    /// Why the last message was not taken, until one is.
    private(set) var failure: PhoneFailure?
    private(set) var isTesting = false

    @ObservationIgnored private let line: any PhoneLine
    @ObservationIgnored private let connection: PhoneConnection
    @ObservationIgnored private let choices: PhoneChoices
    @ObservationIgnored private let now: () -> Date

    init(_ line: any PhoneLine, _ connection: PhoneConnection, _ choices: PhoneChoices, now: @escaping () -> Date) {
        (self.line, self.connection, self.choices, self.now) = (line, connection, choices, now)
    }

    func sendTest() {
        guard !isTesting else { return }
        isTesting = true
        Task {
            await send(PhoneMessage(PhoneFact(.claude, .test)))
            isTesting = false
        }
    }

    /// Once, whatever becomes of it. Without a chat to nobody.
    func send(_ message: PhoneMessage) async {
        await connection.load(isExpected: true) // at the start of the app it may not be known yet
        guard let secret = connection.secret else { return }
        let failure: PhoneFailure?
        do throws(PhoneFailure) {
            try await line.send(message.telling(session: choices.sendsSessions, project: choices.sendsNames, question: choices.sendsQuestions), by: secret)
            failure = nil
        } catch { failure = error }
        guard connection.secret == secret else { return } // the user has disconnected meanwhile
        switch failure {
        case nil: (self.failure, choices.taken) = (nil, now())
        case .notLinked: connection.lose(.stopped)
        case .blocked: connection.lose(.blocked)
        case .soon, .day, .busy, .unreachable, .refused: self.failure = failure
        }
    }

    /// Another chat, or none: nothing is known of messages to it.
    func startOver() { (failure, choices.taken) = (nil, nil) }
}
