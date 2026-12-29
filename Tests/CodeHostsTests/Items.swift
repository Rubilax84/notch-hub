@testable import CodeHosts
import Foundation

let start = Date(timeIntervalSince1970: 1_798_391_700) // 2026-12-27 17:15 UTC
let hub = CodeLogin(host: "GitHub"), work = CodeLogin(host: "GitHub", profile: "work"), lab = CodeLogin(host: "GitLab")

func build(_ state: CodeBuild.State, _ minutes: Double = 5) -> CodeBuild { CodeBuild(state, since: start - minutes * 60) }

/// Invented, like all names in the tests.
func request(
    _ number: Int, _ build: CodeBuild? = nil, _ standing: CodeRequest.Standing = .open, role: CodeRequest.Role = .author, isDraft: Bool = false, asksForChanges: Bool = false,
    commit: String = "c1", ago minutes: Double = 30, since began: Double? = nil
) -> CodeItem {
    CodeItem(
        id: .init(host: "GitHub", project: "acme/rocket", name: "#\(number)"), title: "Request \(number)", link: nil, commit: commit,
        changed: start - minutes * 60, build: build, request: CodeRequest(role: role, isDraft: isDraft, standing: standing, asksForChanges: asksForChanges, since: began.map { start - $0 * 60 })
    )
}

func branch(_ build: CodeBuild?, _ name: String = "main", commit: String = "b1") -> CodeItem {
    CodeItem(id: .init(host: "GitHub", project: "acme/rocket", name: name), title: name, link: nil, commit: commit, changed: start, build: build, request: nil)
}

func report(mine: [CodeItem]? = [], asked: [CodeItem]? = [], builds: [CodeItem]? = []) -> CodeReport { CodeReport(mine: mine, asked: asked, builds: builds) }
