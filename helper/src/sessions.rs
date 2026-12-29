//! The files in which Claude Code keeps what each of its sessions is doing: `sessions/<pid>.json` in each of its config folders.
//! They are passed on as they are. What they say is read on the Mac.

use crate::frame::ROOM;
use crate::process::{Process, Processes};
use std::collections::BTreeSet;
use std::fs::{self, File};
use std::io::{self, Read};
use std::path::{Path, PathBuf};
use std::time::SystemTime;

const MOST_FILES: usize = 200;
const MOST_BYTES: u64 = 1_048_576;
/// Before a list stands the time at which it is told.
pub const LIST_ROOM: usize = ROOM - size_of::<u64>();

/// All sessions whose process runs, as the hub is told of them. An error when it cannot be said now which there are:
/// a list with some left out would say that these are over.
pub fn list(home: &Path, processes: &dyn Processes) -> io::Result<Vec<u8>> {
    let mut files = BTreeSet::new();
    for folder in folders(home)? {
        files.extend(session_files(&folder)?);
    }
    let mut list = Vec::new();
    // A session that was killed leaves its file behind, so only those that live are counted.
    let live = files.into_iter().filter_map(|(id, path)| processes.find(id).map(|process| (id, path, process)));
    for (id, path, process) in live.take(MOST_FILES) {
        let Some(text) = contents(&path)? else { continue };
        let entry = entry(id, &process, &text);
        // One that is too large for what is left must not keep out the others.
        if list.len() + entry.len() <= LIST_ROOM {
            list.extend(entry);
        }
    }
    Ok(list)
}

/// The list with the time of this computer, in milliseconds since 1970: that of the Mac may be another.
pub fn told_at(time: SystemTime, list: &[u8]) -> Vec<u8> {
    let time = time.duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default().as_millis() as u64;
    [&time.to_be_bytes()[..], list].concat()
}

fn entry(id: u32, process: &Process, text: &[u8]) -> Vec<u8> {
    let length = text.len() as u32; // at most `MOST_BYTES`
    [&id.to_be_bytes()[..], &[u8::from(process.is_printing)], &process.start.to_be_bytes(), &length.to_be_bytes(), text].concat()
}

/// The folders of sessions of all logins, each once, also where one is a link to another.
fn folders(home: &Path) -> io::Result<BTreeSet<PathBuf>> {
    let mut found = BTreeSet::new();
    for entry in fs::read_dir(home)? {
        let entry = entry?;
        let name = entry.file_name();
        if name == ".claude" || name.as_encoded_bytes().starts_with(b".claude-") {
            found.extend(fs::canonicalize(entry.path().join("sessions")).ok());
        }
    }
    Ok(found)
}

/// Those named after a process. Keys and other files stand beside them and are never opened.
fn session_files(folder: &Path) -> io::Result<Vec<(u32, PathBuf)>> {
    let entries = match fs::read_dir(folder) {
        // Not a folder, not ours, or just removed: no session of this user is in it.
        Err(error) if matches!(error.kind(), io::ErrorKind::NotADirectory | io::ErrorKind::PermissionDenied | io::ErrorKind::NotFound) => {
            return Ok(Vec::new());
        }
        entries => entries?,
    };
    let mut found = Vec::new();
    for entry in entries {
        let path = entry?.path();
        found.extend(process_of(&path).map(|id| (id, path)));
    }
    Ok(found)
}

fn process_of(file: &Path) -> Option<u32> {
    let name = file.file_name()?.to_str()?.strip_suffix(".json")?;
    // `parse` alone would take a plus sign as well.
    if name.bytes().all(|byte| byte.is_ascii_digit()) { name.parse().ok() } else { None }
}

/// `None` when it is gone, is no plain file or is too large.
fn contents(file: &Path) -> io::Result<Option<Vec<u8>>> {
    let missing = |error: io::Error| {
        let is_answer = matches!(error.kind(), io::ErrorKind::NotFound | io::ErrorKind::PermissionDenied);
        if is_answer { Ok(None) } else { Err(error) }
    };
    match fs::metadata(file) {
        Err(error) => return missing(error),
        // Opening a pipe would wait for somebody to write into it.
        Ok(facts) if !facts.is_file() => return Ok(None),
        Ok(_) => {}
    }
    let mut all = Vec::new();
    match File::open(file) {
        Err(error) => return missing(error),
        Ok(file) => file.take(MOST_BYTES + 1).read_to_end(&mut all)?,
    };
    Ok((all.len() as u64 <= MOST_BYTES).then_some(all))
}
