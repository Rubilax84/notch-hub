import Core

/// How agents are to go on after a plan that was approved from the notch.
public enum PlanRule: Equatable, Sendable {
    /// The user says it on each card.
    case asked
    case always(WorkMode)
    /// In the mode from before the plan. The user is asked where nobody knows it.
    case asBefore

    /// Those that have a button of their own on the card of `plan`, named after them. Empty where one was chosen for all plans.
    func choices(for plan: Plan) -> [WorkMode] {
        switch self {
        case .asked: WorkMode.offered
        case .always: []
        case .asBefore: plan.before.map { [$0] } ?? WorkMode.offered
        }
    }
}
