import RemoteHosts

/// What is run on a server to set it up and to take that back. Each prints lines of its own (`ServerWords`) among whatever the server says besides.
///
/// They are for any `sh`, and stand in single quotes in a command (`RemoteCommand`): no `'`, `\`, `!` or new line.
/// The files of an agent are changed by that agent alone.
struct ServerScripts {
    /// The plugin and the catalogue it is in, as every agent there knows them.
    static let plugin = "notch-hub-remote@notch-hub-remote"

    let agents: [ServerAgent]

    /// Which system it is, and which agents are there. Changes nothing.
    var look: RemoteCommand {
        command("""
            say "system=$(uname -sm)"; for a in $agents; do say "$a=$(command -v "$a")"; done
            """)
    }

    /// Reads the size of the helper in a line, and then the helper. It takes the place of an older one only when all the rest is done.
    /// An agent that does not take the plugin in is left as it was, and the others go on; without any of them all is taken back. An older helper that
    /// stays lays out its own plugins again: it does not know what the newer ones say to it.
    /// Of each agent that is there it says what plugins that has now, or nothing where it failed, and which had ours before.
    var setUp: RemoteCommand {
        command("""
            n="$d/notch-remote.new"; was=1; laid=0; had=" "; new=" "; mute=" "; ok=0; \
            stop() { rm -f "$n"; for a in $new; do "${a}_drop"; done; if [ "$was" = 0 ]; then forget; elif [ "$laid" = 1 ]; then "$d/notch-remote" catalogue >/dev/null 2>&1; fi; rmdir "$d" 2>/dev/null; say "failed=$1"; exit 0; }; \
            read size; [ -L "$d" ] && stop folder; mkdir -p "$d" && [ -O "$d" ] && chmod 700 "$d" || stop folder; \
            rm -f "$n"; cat > "$n"; [ "$(wc -c < "$n")" -eq "$size" ] && chmod 700 "$n" || stop helper; \
            was=0; [ -e "$d/notch-remote" ] && was=1; \
            for a in $agents; do if here "$a"; then case "$("${a}_list")" in *"$p"*) had="$had$a "; was=1;; "") mute="$mute$a ";; esac; fi; done; \
            laid=1; "$n" catalogue || stop helper; \
            for a in $agents; do here "$a" || continue; now=; \
            case "$mute" in *" $a "*) ;; *) "${a}_take" && now=$("${a}_list");; esac; \
            case "$now" in *"$p"*) ok=1; case "$had" in *" $a "*) ;; *) new="$new$a ";; esac;; \
            *) now=; case "$had$mute" in *" $a "*) ;; *) "${a}_drop";; esac;; esac; \
            say "$a=$now"; done; \
            [ "$ok" = 1 ] || stop plugin; mv -f "$n" "$d/notch-remote" || stop helper; \
            say "was=$was"; say "had=$had"; say "done=yes"
            """)
    }

    /// Removes only what has a name of ours. Where an agent does not give the plugin up, or does not say, all stays, and those that have given it up
    /// take it in again.
    var remove: RemoteCommand {
        command("""
            gone=; for a in $agents; do here "$a" || continue; had=$("${a}_list"); "${a}_drop"; \
            case "$("${a}_list")" in *"$p"*) ;; "") "${a}_may_have" || continue;; \
            *) case "$had" in *"$p"*) gone="$gone $a";; esac; continue;; esac; \
            for b in $gone; do "${b}_take"; done; say "kept=$a"; say "failed=plugin"; exit 0; done; \
            if [ -d "$d" ] && [ -O "$d" ]; then [ -L "$d" ] || { forget; rm -f "$d/notch-remote" "$d/notch-remote.new" "$d/hook.sock" \
            "$d"/hook-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f].sock; rmdir "$d" 2>/dev/null; }; fi; \
            if [ -e "$d/notch-remote" ]; then say "failed=folder"; else say "done=yes"; fi
            """)
    }

    /// Has the agents give the plugin up, and leaves all the rest.
    var giveUp: RemoteCommand {
        command("""
            for a in $agents; do "${a}_drop"; done; say "done=yes"
            """)
    }

    private func command(_ script: StaticString) -> RemoteCommand {
        RemoteCommand([Self.words, "agents=\""] + agents.flatMap { [$0.program, " "] } + ["\"; ", Self.programs] + agents.flatMap { [$0.commands, " "] } + [script])
    }

    /// Goes on to its end when the connection is gone: half of it would be worse than either. A line of ours begins a new line in any case.
    private static let words: StaticString = """
        trap "" HUP PIPE; umask 077; say() { echo; printf "notch-hub:%s" "$1"; echo; }; \
        [ -n "$HOME" ] || exit 1; d="$HOME/.notch-hub"; m=notch-hub-remote; p=$m@$m; \

        """

    /// An agent is often known only to a shell that somebody types in, and what it is written for as well. The places after that are those that
    /// installers use. Such a shell heeds nothing but KILL. `timeout` is there nearly always, but not on a Mac before macOS 27, where Perl does the same:
    /// it ends the program with all that this has started, once it has run too long. Without either our own limit is left.
    private static let programs: StaticString = """
        limit() { how=$1; s=$2; shift 2; if command -v timeout >/dev/null 2>&1; then timeout -s "$how" "$s" "$@"; \
        elif command -v perl >/dev/null 2>&1; then perl -e "use POSIX (); @me = POSIX::getpid(); setpgrp; @limit = splice(@ARGV, 0, 2); \
        if (fork) { exec {@ARGV[0]} @ARGV; exit 127 } close STDIN; close STDOUT; close STDERR; \
        for (1..@limit[1]) { sleep 1; getppid == @me[0] or exit } kill(join(q(), q(-), @limit[0]), @me[0])" "$how" "$s" "$@"; else "$@"; fi; }; \
        path=$(limit KILL 10 "${SHELL:-/bin/sh}" -ilc env </dev/null 2>/dev/null | sed -n "s/^PATH=//p" | tail -n 1); \
        [ -n "$path" ] && PATH="$path:$PATH"; \
        PATH="$PATH:$HOME/.local/bin:$HOME/.bun/bin:$HOME/.volta/bin:$HOME/.npm-global/bin:/opt/homebrew/bin:/usr/local/bin"; export PATH; \
        ask() { limit TERM 40 "$@" </dev/null >/dev/null 2>&1; }; \
        tell() { limit TERM 40 "$@" </dev/null 2>/dev/null | tr -d "[:cntrl:]"; }; \
        here() { command -v "$1" >/dev/null; }; \
        forget() { for a in $agents; do "${a}_forget"; done; }; \

        """
}
