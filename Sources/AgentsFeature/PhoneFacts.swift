import Core
import Foundation
import PhoneWords

/// What the phone is told of agents: which one, what kind of thing, and where. Never what the agent has written.
extension AgentSource {
    /// `nil` for one that the relay has no name for. Of the computer it works on nothing is told.
    private var phoneAgent: PhoneFact.Agent? { PhoneFact.Agent(rawValue: name.lowercased()) }

    func phoneFact(_ matter: PhoneFact.Matter, in folder: String?) -> PhoneFact? { phoneAgent.map { PhoneFact($0, matter, in: folder) } }
}

extension CardFace {
    /// `nil` for a card that only tells what became of a request.
    var phone: PhoneFact? {
        switch kind {
        case .request, .sending, .notice(.needsMoreThanYesOrNo), .notice(.unreadable), .notice(.tooLong), .notice(.unprovenClient), .notice(.notAllTold):
            request.source.phoneFact(.waits(phoneWhat), in: request.folder)
        case .notice(.checkInAgent), .notice(.timeIsUp), .unconfirmed: nil
        }
    }

    private var phoneWhat: PhoneFact.What? {
        switch request.ask {
        case .questions: .question
        case .plan: .plan
        case .leave where kind == .notice(.needsMoreThanYesOrNo): .question
        case .leave: request.tool.map { AskedTool($0).phone }
        }
    }
}

private extension AskedTool {
    var phone: PhoneFact.What {
        switch self {
        case .command: .command
        case .editFile, .editFiles: .edit
        case .read: .read
        case .fetch, .search: .web
        case .other: .tool
        }
    }
}

extension SessionRow {
    /// `nil` while nobody has to come for it.
    var phone: PhoneFact? {
        switch status {
        case .waiting: fact(.waits(nil))
        // It asks something of its own, which no card tells.
        case .asking: fact(.waits(.question))
        case .stopped: fact(.failed(finished?.cause?.phone))
        case .finished, .working, .background, .idle, .unknown: nil
        }
    }

    private func fact(_ matter: PhoneFact.Matter) -> PhoneFact? { session.id.source.phoneFact(matter, in: session.folder.path(percentEncoded: false)) }
}

private extension StopCause {
    var phone: PhoneFact.Why? {
        switch self {
        case .tooManyRequests: .limit
        case .billing: .billing
        case .signIn: .signIn
        case .other: nil
        }
    }
}
