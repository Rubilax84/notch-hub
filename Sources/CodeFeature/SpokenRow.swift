import CodeHosts
import SpokenWords

extension CodeRow {
    /// By its project alone: a title, a branch and a number stand in the hub.
    var spoken: Spoken {
        Spoken(front.state == .failed ? .failed : .news) { [self] in
            // GitLab counts its requests with "!" and calls them so.
            let request = id.name.hasPrefix("!") ? "merge request" : "pull request"
            let words = switch front.state {
            case .failed: "A build has failed"
            case .conflict: "A \(request) has a conflict"
            case .changesRequested: "A \(request) needs changes"
            default: "A \(request) is waiting for your review"
            }
            return SpokenPhrase(words, SpokenName(projectIn: id.project).map { "in \($0.words)" })
        }
    }
}
