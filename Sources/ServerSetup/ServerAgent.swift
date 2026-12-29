import Foundation

/// An agent as it is set up on a server: it takes the hub's plugin in, and gives it up, by its own commands alone.
public struct ServerAgent: Sendable {
    /// What a sentence calls it.
    let name: String
    /// What its program is called there. The functions in `commands` begin with it.
    let program: StaticString
    /// For any `sh`, without the signs that `RemoteCommand` forbids: `<program>_list` prints what plugins it has, and nothing when it cannot tell;
    /// `_take` has it take in the plugin `$p` from its catalogue in `$d`, or a later one in the place of an earlier; `_drop` has it give that up;
    /// `_may_have` is asked of one that cannot tell what it has; `_forget` removes the files that the helper has laid out for it (`helper/src/catalogue.rs`).
    /// They have `ask` and `tell` (`ServerScripts`) to run it with, `$d` for our folder, `$m` for the catalogue.
    let commands: StaticString
    /// Whether the plugin works in every session, by what `_list` has printed.
    let runs: @Sendable (_ plugin: String, _ list: Data) -> Bool

    public init(name: String, program: StaticString, commands: StaticString, runs: @escaping @Sendable (_ plugin: String, _ list: Data) -> Bool) {
        self.name = name
        self.program = program
        self.commands = commands
        self.runs = runs
    }

    /// By which the scripts speak of it.
    var word: String { "\(program)" }
}
