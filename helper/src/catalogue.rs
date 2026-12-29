//! The plugin for Claude Code with the catalogue it is installed from, in a folder of their own in `~/.notch-hub`.
//! They come with the program, so that nothing else has to be brought to a server.

use crate::folder::Folder;
use std::fs::{self, DirBuilder, OpenOptions};
use std::io::{self, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::Path;

/// Claude keeps a copy of a plugin until its version changes: whoever changes `hooks.json` changes the version in `plugin.json`.
const FILES: [(&str, &str); 3] = [
    (".claude-plugin/marketplace.json", include_str!("../plugin/marketplace.json")),
    ("plugin/.claude-plugin/plugin.json", include_str!("../plugin/plugin.json")),
    ("plugin/hooks/hooks.json", include_str!("../plugin/hooks.json")),
];

/// Puts them where they belong, each as a whole.
pub fn write(folder: &Folder) -> io::Result<()> {
    let root = folder.path().join("claude");
    for (name, text) in FILES {
        put(&root.join(name), text)?;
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
