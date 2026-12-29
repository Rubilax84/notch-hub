import CodeHosts
import Foundation
import NotchShell
import Observation
import SwiftUI

/// Requests and builds as the screen shows them. `CodeAsker` sees to it that they are asked for.
@MainActor @Observable
public final class CodeStore {
    /// In groups, with the most urgent and the counts.
    private(set) var list = CodeList()
    private(set) var tidings = CodeTidings()
    /// What did not work with those that have told something before.
    private(set) var troubles: [CodeLogin: CodeTrouble] = [:]
    /// There are rows of more than one host.
    private(set) var hasSeveralHosts = false
    /// As far as anybody was asked: before the first round it is not known.
    private(set) var isNobodySignedIn = false

    /// `nil` when there is nothing to show.
    var summary: CodeSummary? { CodeSummary(list, troubles: troubles) }

    @ObservationIgnored private var book = CodeBook()
    /// Those that have said so when they were last asked.
    @ObservationIgnored private var signedOut: Set<CodeLogin> = []
    @ObservationIgnored private let asker: CodeAsker
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let onChange: () -> Void

    /// `hosts` tells who can be asked now; it only looks at files. `wait` lets seconds pass, those included in which the Mac sleeps.
    public init(
        hosts: @escaping @Sendable () -> [any CodeHost], news: any CodeNews, now: @escaping () -> Date = { .now },
        wait: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0), clock: .continuous) },
        onChange: @escaping () -> Void
    ) {
        asker = CodeAsker(hosts: hosts, news: news, now: now, wait: wait)
        self.now = now
        self.onChange = onChange
    }

    /// Somebody looks, until this is cancelled.
    func watch() async { await asker.watch() }

    /// Works until it is cancelled.
    public func follow() async { await asker.follow(hear: { hear($0, from: $1) }, meet: { keep(only: $0) }) }

    func markSeen() {
        tidings.markSeen()
        onChange()
    }

    /// Tells whether the user waits for a build there.
    private func hear(_ answer: CodeAnswer, from login: CodeLogin) -> Bool {
        if answer == .signedOut { signedOut.insert(login) } else { signedOut.remove(login) }
        switch answer {
        case .told(let report):
            let isOld = !book.knowsAll(of: login)
            book.hear(report, from: login)
            tidings.hear(book.items(of: login, at: now()), of: book.items(at: now()), isOld: isOld)
        case .signedOut: forget(login)
        case .refused, .silent: break
        }
        // One that never told anything may not be in use at all, so nothing complains of it.
        troubles[login] = book.logins.contains(login) ? CodeTrouble(answer) : nil
        show()
        return book.isBuilding(for: login, at: now())
    }

    /// A login that is not there any more takes its rows along.
    private func keep(only logins: [CodeLogin]) {
        book.logins.subtracting(logins).forEach(forget)
        isNobodySignedIn = signedOut.isSuperset(of: logins)
        show()
    }

    private func forget(_ login: CodeLogin) {
        book.forget(login)
        troubles[login] = nil
        tidings.settle(book.items(at: now()))
    }

    private func show() {
        withAnimation(Motion.change) {
            list = CodeList(book.rows(at: now()))
            hasSeveralHosts = Set(book.logins.map(\.host)).count > 1
        }
        onChange()
    }
}

/// Why something may be missing from the list.
enum CodeTrouble: Equatable {
    case silent, refused, partial

    /// `nil` when nothing is.
    init?(_ answer: CodeAnswer) {
        switch answer {
        case .told(let report):
            guard report.isPartial else { return nil }
            self = report.refusal == nil ? .partial : .refused
        case .signedOut: return nil
        case .refused: self = .refused
        case .silent: self = .silent
        }
    }
}
