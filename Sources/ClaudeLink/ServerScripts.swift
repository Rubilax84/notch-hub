import RemoteHosts

/// What is run on a server to set it up and to take that back. Each prints lines of its own (`ServerWords`) among whatever the server says besides.
///
/// They are for any `sh`, and stand in single quotes in a command (`RemoteCommand`): no `'`, `\`, `!` or new line.
/// Claude's own files are changed by Claude alone.
enum ServerScripts {
    /// Which system it is, and whether Claude is there. Changes nothing.
    static let look = RemoteCommand(words, findClaude, """
        say "system=$(uname -sm)"; say "claude=$(command -v claude)"
        """)

    /// Reads the size of the helper in a line, and then the helper. It takes the place of an older one only when all the rest is done.
    static let setUp = RemoteCommand(words, folder, findClaude, forget, """
        n="$d/notch-remote.new"; was=1; \
        stop() { rm -f "$n"; if [ "$was" = 0 ]; then give_up; forget; fi; rmdir "$d" 2>/dev/null; say "failed=$1"; exit 0; }; \
        read size; [ -L "$d" ] && stop folder; mkdir -p "$d" && [ -O "$d" ] && chmod 700 "$d" || stop folder; \
        cat > "$n"; [ "$(wc -c < "$n")" -eq "$size" ] && chmod 700 "$n" || stop helper; \
        was=0; list | grep -q "$p" && was=1; [ -e "$d/notch-remote" ] && was=1; "$n" catalogue || stop helper; \
        ask plugin marketplace add "$d/claude" && ask plugin install "$p" || stop plugin; ask plugin update "$p"; \
        now=$(list); case "$now" in *"$p"*) ;; *) stop plugin;; esac; \
        mv -f "$n" "$d/notch-remote" || stop helper; \
        say "was=$was"; say "list=$now"; say "done=yes"
        """)

    /// Removes only what has a name of ours. Where Claude does not give the plugin up, or does not say, all stays.
    static let remove = RemoteCommand(words, folder, findClaude, forget, """
        if command -v claude >/dev/null; then give_up; case "$(list)" in *"$p"*|"") say "failed=plugin"; exit 0;; esac; fi; \
        if [ -d "$d" ] && [ -O "$d" ]; then [ -L "$d" ] || { forget; rm -f "$d/notch-remote" "$d/notch-remote.new" "$d/hook.sock" \
        "$d"/hook-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f].sock; rmdir "$d" 2>/dev/null; }; fi; \
        if [ -e "$d/notch-remote" ]; then say "failed=folder"; else say "done=yes"; fi
        """)

    /// Goes on to its end when the connection is gone: half of it would be worse than either. A line of ours begins a new line in any case.
    private static let words: StaticString = """
        trap "" HUP PIPE; umask 077; say() { echo; printf "notch-hub:%s" "$1"; echo; }; \

        """

    private static let folder: StaticString = """
        [ -n "$HOME" ] || exit 1; d="$HOME/.notch-hub"; p=notch-hub-remote@notch-hub-remote; \

        """

    /// Claude is often known only to a shell that somebody types in, and what it is written for as well. The places after that are those of its
    /// own installers. Such a shell heeds nothing but KILL. `timeout` is there nearly always, but not on a Mac before macOS 27, where Perl does the same:
    /// it ends the program with all that this has started, once it has run too long. Without either our own limit is left.
    private static let findClaude: StaticString = """
        limit() { how=$1; s=$2; shift 2; if command -v timeout >/dev/null 2>&1; then timeout -s "$how" "$s" "$@"; \
        elif command -v perl >/dev/null 2>&1; then perl -e "use POSIX (); @me = POSIX::getpid(); setpgrp; @limit = splice(@ARGV, 0, 2); \
        if (fork) { exec {@ARGV[0]} @ARGV; exit 127 } close STDIN; close STDOUT; close STDERR; \
        for (1..@limit[1]) { sleep 1; getppid == @me[0] or exit } kill(join(q(), q(-), @limit[0]), @me[0])" "$how" "$s" "$@"; else "$@"; fi; }; \
        path=$(limit KILL 10 "${SHELL:-/bin/sh}" -ilc env </dev/null 2>/dev/null | sed -n "s/^PATH=//p" | tail -n 1); \
        [ -n "$path" ] && PATH="$path:$PATH"; \
        PATH="$PATH:$HOME/.local/bin:$HOME/.claude/local:$HOME/.bun/bin:$HOME/.volta/bin:$HOME/.npm-global/bin:/opt/homebrew/bin:/usr/local/bin"; \
        export PATH DISABLE_AUTOUPDATER=1; unset CLAUDE_CONFIG_DIR; \
        ask() { limit TERM 40 claude "$@" </dev/null >/dev/null 2>&1; }; \
        list() { limit TERM 40 claude plugin list --json </dev/null 2>/dev/null | tr -d "[:cntrl:]"; }; \

        """

    /// The plugin from Claude, and its files, as `helper/src/catalogue.rs` lays them out.
    private static let forget: StaticString = """
        give_up() { ask plugin uninstall "$p"; ask plugin marketplace remove notch-hub-remote; }; \
        forget() { c="$d/claude"; rm -f "$c/.claude-plugin/marketplace.json" "$c/plugin/.claude-plugin/plugin.json" "$c/plugin/hooks/hooks.json"; \
        rmdir "$c/.claude-plugin" "$c/plugin/.claude-plugin" "$c/plugin/hooks" "$c/plugin" "$c" 2>/dev/null; }; \

        """
}
