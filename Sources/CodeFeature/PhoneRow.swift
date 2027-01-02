import CodeHosts
import PhoneWords

extension CodeRow {
    /// What the phone is told: a failed build or a review, and its project. `nil` for all else that is wrong, for that can wait until the user is back.
    /// A title, a branch and a number stand in the hub alone.
    var phone: PhoneFact? {
        switch front.state {
        case .failed: .build(in: id.project)
        case .reviewAsked: .review(in: id.project)
        default: nil
        }
    }
}
