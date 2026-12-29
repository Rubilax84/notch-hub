import Foundation

/// What each login told last.
public struct CodeBook: Sendable {
    /// A build of a branch that is older than this concerns nobody any more.
    static let stands: TimeInterval = 7 * 24 * 60 * 60

    private var reports: [CodeLogin: CodeReport] = [:]

    public init() {}

    /// A part that was not told stays as it was.
    public mutating func hear(_ report: CodeReport, from login: CodeLogin) {
        let last = reports[login]
        reports[login] = CodeReport(
            mine: report.mine ?? last?.mine, asked: report.asked ?? last?.asked, builds: report.builds ?? last?.builds, isPartial: report.isPartial
        )
    }

    /// It cannot say any more how it stands with what it has told. It goes on being known, and what it tells next is not new.
    public mutating func empty(_ login: CodeLogin) {
        if reports[login] != nil { reports[login] = CodeReport(mine: nil, asked: nil, builds: nil) }
    }

    public mutating func forget(_ login: CodeLogin) { reports[login] = nil }

    /// Those that have told something.
    public var logins: Set<CodeLogin> { Set(reports.keys) }

    /// Each part has been told at least once. Until then something in it may be new only to us.
    public func knowsAll(of login: CodeLogin) -> Bool {
        reports[login].map { $0.mine != nil && $0.asked != nil && $0.builds != nil } ?? false
    }

    /// All that is told by one login, or by all of them.
    public func items(of login: CodeLogin? = nil, at now: Date) -> [CodeItem] {
        reports.filter { login == nil || $0.key == login }.values.flatMap { report in
            (report.mine ?? []) + (report.asked ?? []) + (report.builds ?? []).filter { item in
                item.build.map { now.timeIntervalSince($0.since) < Self.stands } ?? false
            }
        }
    }

    /// What needs the user first, then the newest. What two logins see is there once. `isPutAway`: the user is done with it.
    public func rows(at now: Date, isPutAway: (CodeItem.ID, CodeWant) -> Bool = { _, _ in false }) -> [CodeRow] {
        var known: Set<CodeItem.ID> = []
        return items(at: now).map { CodeRow($0, at: now, isPutAway: isPutAway) }
            .sorted {
                ($0.kind.rawValue, $1.status.latest, $0.id.host, $0.id.project, $0.id.name)
                    < ($1.kind.rawValue, $0.status.latest, $1.id.host, $1.id.project, $1.id.name)
            }
            .filter { known.insert($0.id).inserted }
    }

    /// Something is being built there that the user waits for: not what they are only to review.
    public func isBuilding(for login: CodeLogin, at now: Date) -> Bool {
        items(of: login, at: now).contains { $0.request?.role != .reviewer && $0.build?.state(at: now) == .running }
    }
}
