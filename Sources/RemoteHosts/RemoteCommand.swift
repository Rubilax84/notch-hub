/// What is run on another computer. It is written in this program from its first to its last letter: no name and no text from elsewhere can get
/// into it, and what differs from server to server goes over its input.
public struct RemoteCommand: Sendable {
    /// The helper, for as long as the connection holds, behind a line that says which one it is (`HelperStart`).
    /// The number at the end is that of the messages: `RemoteFrame` here, `helper/src/bridge.rs` there.
    public static let bridge = RemoteCommand("""
        h="$HOME/.notch-hub/notch-remote"; echo; printf "notch-hub:helper=%s" "$("$h" version </dev/null 2>/dev/null)"; echo; exec "$h" bridge 1
        """)

    /// One line for the user's shell on the server, which may be of any kind: it only has to hand the script to `sh`.
    public let text: String

    /// `script` for `sh`, in pieces. It stands in single quotes, in which some shells still read `\`, `!` or a new line in their own way:
    /// so it has none of these, nor a single quote.
    public init(_ script: StaticString...) { text = "exec sh -c '" + script.map { "\($0)" }.joined() + "'" }
}
