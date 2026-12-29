import ServerSetup

extension ServerAgent {
    /// Codex, with the plugin in its usual login. The user has to trust the hook at its next start: that is never done for them.
    /// Without the name of the catalogue Codex 0.180 asks its server for the list, and may wait for minutes. An earlier one knows no plugins at all:
    /// it cannot tell what it has, and what it has is only read in its settings.
    public static let codex = ServerAgent(name: "Codex", program: "codex", commands: """
        unset CODEX_HOME; \
        codex_list() { tell codex plugin list --json --marketplace "$m"; }; \
        codex_take() { ask codex plugin marketplace add "$d/codex" || { ask codex plugin marketplace remove "$m"; ask codex plugin marketplace add "$d/codex"; } \
        || return 1; ask codex plugin add "$p"; }; \
        codex_drop() { ask codex plugin remove "$p"; ask codex plugin marketplace remove "$m"; }; \
        codex_may_have() { grep -q "$m" "$HOME/.codex/config.toml" 2>/dev/null; }; \
        codex_forget() { c="$d/codex"; rm -f "$c/.agents/plugins/marketplace.json" "$c/plugin/.codex-plugin/plugin.json" "$c/plugin/hooks/hooks.json"; \
        rmdir "$c/.agents/plugins" "$c/.agents" "$c/plugin/.codex-plugin" "$c/plugin/hooks" "$c/plugin" "$c" 2>/dev/null; };
        """) { plugin, list in PluginList(list)?.runs(plugin) == true }
}
