import CodeHosts
import Foundation
import HostPrograms

/// The last builds of the main branches the user has pushed to. To ask for projects together with their builds took GitLab
/// more than 12 seconds, so it goes from the pushes to the projects, and to the builds of each.
struct GitLabBuilds {
    struct Refusal: Error { let until: Date? }
    /// It could not be found out.
    struct Silence: Error {}

    /// How many projects are asked about their builds, side by side.
    static let most = 5
    /// How many are looked at for a main branch that was pushed to.
    private static let known = 20
    /// How far back pushes are looked at: a day more than a build is shown for, since GitLab leaves out the day that is named.
    private static let reach: TimeInterval = 8 * 24 * 60 * 60

    let ask: @Sendable ([String]) async -> HostReply

    func look(now: Date) async throws -> [CodeItem] {
        let day = (now - Self.reach).formatted(.iso8601.year().month().day())
        guard let told = try await body(["events?action=pushed&per_page=100&after=\(day)"]),
              let events = HostJSON.decode(HostList<GitLabPush>.self, from: told)?.entries else { throw Silence() }
        let pushes = events.filter(\.isOfBranch)
        // The newest first, as they were told.
        let numbers = pushes.map(\.project_id).reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }.prefix(Self.known)
        guard !numbers.isEmpty else { return [] }

        let mains = try await projects(numbers).compactMap { project in
            let commits = pushes.filter { $0.project_id == project.number && $0.push_data.ref == project.mainBranch }.compactMap(\.push_data.commit_to)
            return commits.isEmpty ? nil : (project, commits)
        }
        return try await withThrowingTaskGroup(of: CodeItem?.self) { group in
            for (project, commits) in mains.prefix(Self.most) { group.addTask { try await build(of: project, commits: commits) } }
            return try await group.reduce(into: []) { if let item = $1 { $0.append(item) } }
        }
    }

    /// In the order of their numbers.
    private func projects(_ numbers: some Collection<Int>) async throws -> [GitLabProject] {
        let ids = numbers.map { "\"gid://gitlab/Project/\($0)\"" }.joined(separator: ", ")
        let query = "query { projects(ids: [\(ids)]) { nodes { id fullPath repository { rootRef } } } }"
        guard let told = try await body(["graphql", "-f", "query=" + query]),
              let projects = HostJSON.decode(GitLabProjects.self, from: told)?.data.projects.nodes.entries else { throw Silence() }
        return numbers.compactMap { number in projects.first { $0.number == number } }
    }

    /// `nil` when nothing is built, or the last build is of somebody else's commit.
    private func build(of project: GitLabProject, commits: [String]) async throws -> CodeItem? {
        guard let number = project.number, let branch = project.mainBranch, let name = branch.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        // A project may have its builds switched off: then it declines.
        guard let told = try await body(["projects/\(number)/pipelines?ref=\(name)&per_page=1"]) else { return nil }
        guard let pipelines = HostJSON.decode([GitLabPipeline].self, from: told) else { throw Silence() }
        return pipelines.first.flatMap { commits.contains($0.sha) ? $0.item(of: project.fullPath, branch: branch) : nil }
    }

    /// `nil` when it is not to be had.
    private func body(_ arguments: [String]) async throws -> Data? {
        switch await ask(arguments) {
        case .told(let body, _): return body
        case .declined: return nil
        case .refused(let until): throw Refusal(until: until)
        case .signedOut, .silent: throw Silence()
        }
    }
}
