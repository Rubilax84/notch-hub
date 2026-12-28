import ClaudeProgram
import Foundation

/// `.claude.json`: whether somebody is signed in, and when Claude last fetched the usage. Not a file of keys, and nothing else is taken from it.
struct AccountFile: Decodable {
    private struct Usage: Decodable { let fetchedAtMs: Double? }
    private enum Key: CodingKey { case oauthAccount, cachedUsageUtilization }

    /// To an account that has limits. With a key alone there are none.
    let isSignedIn: Bool
    let fetched: Date?

    /// `nil` when there is none, or it cannot be read.
    init?(of profile: ClaudeProfile) {
        guard let data = try? Data(contentsOf: profile.accountFile),
              let file = try? JSONDecoder().decode(AccountFile.self, from: data) else { return nil }
        self = file
    }

    init(from decoder: any Decoder) throws {
        let file = try decoder.container(keyedBy: Key.self)
        isSignedIn = (try? file.decodeNil(forKey: .oauthAccount)) == false
        fetched = (try? file.decode(Usage.self, forKey: .cachedUsageUtilization))?.fetchedAtMs.map { Date(timeIntervalSince1970: $0 / 1000) }
    }
}
