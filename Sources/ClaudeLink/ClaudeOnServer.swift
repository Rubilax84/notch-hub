import ServerSetup

extension ServerAgent {
    /// Claude Code, with the plugin in its usual login. One of its installers uses a place that no shell knows.
    public static let claude = ServerAgent(name: "Claude Code", program: "claude", commands: """
        PATH="$PATH:$HOME/.claude/local"; export DISABLE_AUTOUPDATER=1; unset CLAUDE_CONFIG_DIR; \
        claude_list() { tell claude plugin list --json; }; \
        claude_take() { ask claude plugin marketplace add "$d/claude" && ask claude plugin install "$p" || return 1; ask claude plugin update "$p"; return 0; }; \
        claude_drop() { ask claude plugin uninstall "$p"; ask claude plugin marketplace remove "$m"; }; \
        claude_may_have() { return 0; }; \
        claude_forget() { c="$d/claude"; rm -f "$c/.claude-plugin/marketplace.json" "$c/plugin/.claude-plugin/plugin.json" "$c/plugin/hooks/hooks.json"; \
        rmdir "$c/.claude-plugin" "$c/plugin/.claude-plugin" "$c/plugin/hooks" "$c/plugin" "$c" 2>/dev/null; };
        """) { plugin, list in PluginList(list)?.runs(plugin) == true }
}
