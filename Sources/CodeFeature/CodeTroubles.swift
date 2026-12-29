import CodeHosts

/// Why something may be missing from the list.
/// By its word the settings keep that the user is done with it.
enum CodeTrouble: String {
    case silent, refused, partial
    case signedOut = "signed out"
    /// Only a part, as at every asking before.
    case neverWhole
}

/// What does not work with each login.
struct CodeTroubles: Equatable {
    private(set) var all: [CodeLogin: CodeTrouble] = [:]
    /// Those that have said so when they were last asked.
    private(set) var signedOut: Set<CodeLogin> = []
    /// Those that have told all they were asked at least once.
    private var whole: Set<CodeLogin> = []

    /// What was otherwise before. A part that is never told is no news, and a line on the page is enough for it.
    var new: [CodeLogin: CodeTrouble] { all.filter { $0.value != .neverWhole } }

    /// `isKnown`: it has told something, now or before.
    mutating func hear(_ answer: CodeAnswer, from login: CodeLogin, isKnown: Bool) {
        if answer == .signedOut { signedOut.insert(login) } else { signedOut.remove(login) }
        if case .told(let report) = answer, !report.isPartial { whole.insert(login) }
        all[login] = isKnown ? trouble(answer, of: login) : nil
    }

    mutating func forget(_ login: CodeLogin) {
        all[login] = nil
        whole.remove(login)
    }

    /// `nil` when nothing is missing.
    private func trouble(_ answer: CodeAnswer, of login: CodeLogin) -> CodeTrouble? {
        switch answer {
        case .told(let report):
            if !report.isPartial { nil } else if report.refusal != nil { .refused } else { whole.contains(login) ? .partial : .neverWhole }
        case .signedOut: .signedOut
        case .refused: .refused
        case .silent: .silent
        }
    }
}
