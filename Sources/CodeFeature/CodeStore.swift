import CodeHosts
import Foundation
import HubKit
import NotchShell
import Observation
import SwiftUI

/// Requests and builds as the screen shows them. `CodeAsker` sees to it that they are asked for.
@MainActor @Observable
public final class CodeStore {
    /// In groups, with the most urgent and the counts.
    private(set) var list = CodeList()
    private(set) var tidings = CodeTidings()
    private var watch = CodeTroubles()
    /// There are rows of more than one host.
    private(set) var hasSeveralHosts = false
    /// As far as anybody was asked: before the first round it is not known.
    private(set) var isNobodySignedIn = false

    /// What did not work with those that have told something before.
    var troubles: [CodeLogin: CodeTrouble] { watch.all }
    /// `nil` when there is nothing to show.
    var summary: CodeSummary? { CodeSummary(list, troubles: watch.new.filter { !seen.has($0, $1) }) }
    /// Something is kept from the tile that is still so.
    var hasPutAway: Bool { list.rows.contains(where: \.hasPutAway) || watch.new.contains { seen.has($0, $1) } }

    @ObservationIgnored private var book = CodeBook()
    @ObservationIgnored private let seen: CodeSeen
    @ObservationIgnored private let asker: CodeAsker
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let onChange: () -> Void

    /// `hosts` tells who can be asked now; it only looks at files. `putAway` has what the user is done with. `wait` lets seconds pass, those included in which the Mac sleeps.
    public init(
        hosts: @escaping @Sendable () -> [any CodeHost], news: any CodeNews, putAway: PutAway = PutAway(), now: @escaping () -> Date = { .now },
        wait: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0), clock: .continuous) },
        onChange: @escaping () -> Void
    ) {
        asker = CodeAsker(hosts: hosts, news: news, now: now, wait: wait)
        seen = CodeSeen(putAway)
        self.now = now
        self.onChange = onChange
    }

    /// Somebody looks, until this is cancelled.
    func watch() async { await asker.watch() }

    /// The hub was opened, whether there is anything of this in it or not.
    func opened() { asker.opened() }

    /// Works until it is cancelled.
    public func follow() async { await asker.follow(hear: { hear($0, from: $1) }, meet: { keep(only: $0) }) }

    func markSeen() {
        tidings.markSeen()
        onChange()
    }

    /// The user is done with what the tile says, until it is otherwise.
    func putAway(_ front: CodeSummary.Front) {
        switch front {
        case .row(let row): seen.put(row, at: now())
        case .notes: seen.put(watch.new, at: now())
        }
        show()
    }

    func takeBack() {
        seen.takeBack()
        show()
    }

    /// Tells whether the user waits for a build there.
    private func hear(_ answer: CodeAnswer, from login: CodeLogin) -> Bool {
        switch answer {
        case .told(let report):
            let isOld = !book.knowsAll(of: login)
            book.hear(report, from: login)
            tidings.hear(book.items(of: login, at: now()), of: book.items(at: now()), isOld: isOld)
        case .signedOut:
            book.empty(login)
            tidings.settle(book.items(at: now()))
        case .refused, .silent: break
        }
        // One that never told anything may not be in use at all, so nothing complains of it.
        watch.hear(answer, from: login, isKnown: book.logins.contains(login))
        show()
        return book.isBuilding(for: login, at: now())
    }

    /// A login that is not there any more takes its rows along.
    private func keep(only logins: [CodeLogin]) {
        for login in book.logins.subtracting(logins) {
            book.forget(login)
            watch.forget(login)
        }
        tidings.settle(book.items(at: now()))
        seen.settle(book, watch.new, isWhole: logins.allSatisfy(book.knowsAll), at: now())
        isNobodySignedIn = watch.signedOut.isSuperset(of: logins)
        show()
    }

    private func show() {
        withAnimation(Motion.change) {
            list = CodeList(book.rows(at: now(), isPutAway: seen.has))
            hasSeveralHosts = Set(book.logins.map(\.host)).count > 1
        }
        onChange()
    }
}
