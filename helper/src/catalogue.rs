//! The plugins for Claude Code and for Codex, each with the catalogue it is installed from, in folders of their own in `~/.notch-hub`.
//! They come with the program, so that nothing else has to be brought to a server.

use crate::folder::Folder;
use std::fs::{self, DirBuilder, OpenOptions};
use std::io::{self, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::Path;

/// Each agent keeps a copy of a plugin until its version changes: whoever changes a `hooks.json` changes the version in the `plugin.json` beside it.
/// Codex then asks the user anew whether to trust the hook. What takes these away again on a server knows them by name:
/// `Sources/ClaudeLink/ClaudeOnServer.swift` and `Sources/CodexLink/CodexOnServer.swift`.
const FILES: [(&str, &str); 6] = [
    ("claude/.claude-plugin/marketplace.json", include_str!("../plugin/claude/marketplace.json")),
    ("claude/plugin/.claude-plugin/plugin.json", include_str!("../plugin/claude/plugin.json")),
    ("claude/plugin/hooks/hooks.json", include_str!("../plugin/claude/hooks.json")),
    ("codex/.agents/plugins/marketplace.json", include_str!("../plugin/codex/marketplace.json")),
    ("codex/plugin/.codex-plugin/plugin.json", include_str!("../plugin/codex/plugin.json")),
    ("codex/plugin/hooks/hooks.json", include_str!("../plugin/codex/hooks.json")),
];

/// Puts them where they belong, each as a whole.
pub fn write(folder: &Folder) -> io::Result<()> {
    for (name, text) in FILES {
        put(&folder.path().join(name), text)?;
    }
    Ok(())
}

fn put(file: &Path, text: &str) -> io::Result<()> {
    let folder = file.parent().ok_or(io::ErrorKind::InvalidInput)?;
    DirBuilder::new().recursive(true).mode(0o700).create(folder)?;
    let aside = file.with_extension("new");
    OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&aside)?.write_all(text.as_bytes())?;
    fs::rename(&aside, file).inspect_err(|_| drop(fs::remove_file(&aside)))
}
