//! The titles of Codex's sessions, from `session_index.jsonl` beside the folder of the rollouts. Read again only when it has changed.

use crate::json;
use std::collections::HashMap;
use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::time::SystemTime;

const MOST_BYTES: u64 = 4_194_304;
/// Nobody reads a longer one, and the Mac does not take it.
const LONGEST: usize = 4096;

#[derive(Default)]
pub struct ThreadNames(HashMap<PathBuf, Index>);

struct Index {
    written: SystemTime,
    /// Each a text of JSON, as it was written.
    names: HashMap<String, String>,
}

impl ThreadNames {
    /// `sessions` is the folder of the rollouts. A session without a title has the name of its folder.
    pub fn name(&mut self, id: &str, sessions: &Path) -> Option<&str> {
        let file = sessions.with_file_name("session_index.jsonl");
        // Of a link this tells that it is one.
        let written = fs::symlink_metadata(&file).ok().filter(|facts| facts.is_file()).and_then(|facts| facts.modified().ok())?;
        if self.0.get(&file).is_none_or(|index| index.written != written) {
            let names = read(&file);
            self.0.insert(file.clone(), Index { written, names });
        }
        self.0.get(&file)?.names.get(id).map(String::as_str)
    }
}

/// The later line counts.
fn read(file: &Path) -> HashMap<String, String> {
    let mut all = Vec::new();
    if File::open(file).and_then(|file| file.take(MOST_BYTES).read_to_end(&mut all)).is_err() {
        return HashMap::new();
    }
    let entries = all.split(|byte| *byte == b'\n').filter_map(|line| {
        let fields = json::fields(line)?;
        let (id, name) = (json::text(&fields, "id")?, json::text(&fields, "thread_name")?);
        (name.len() <= LONGEST).then(|| (id.to_owned(), name.to_owned()))
    });
    entries.collect()
}
