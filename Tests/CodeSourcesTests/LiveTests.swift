@testable import CodeHosts
import Foundation
import GitHubCode
import GitLabCode
import Testing

/// The real hosts, only asked: NOTCH_LIVE=1 swift test --filter LiveCode. It prints numbers, and no name of anything.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_LIVE"] != nil))
struct LiveCode {
    @Test func tellsWhatIsOpen() async {
        let looked = ContinuousClock.now
        let hosts: [any CodeHost] = GitHubLogins().all() + GitLabLogins().all()
        print("PRINT", hosts.count, "logins, found in", looked.duration(to: .now))
        for (index, host) in hosts.enumerated() {
            let began = ContinuousClock.now, answer = await host.look()
            print("PRINT", host.login.host, index, "in", began.duration(to: .now), terminator: ": ")
            guard case .told(let report) = answer else { print(answer); continue }
            var book = CodeBook()
            book.hear(report, from: host.login)
            let rows = book.rows(at: .now)
            print("mine", report.mine?.count ?? -1, "asked", report.asked?.count ?? -1, "builds", report.builds?.count ?? -1, "partial", report.isPartial)
            print("PRINT   ", Dictionary(grouping: rows, by: \.status.state).map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", "),
                  "- without a page:", rows.count { $0.item.link == nil })
        }
    }
}
