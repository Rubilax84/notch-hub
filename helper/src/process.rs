//! What Linux tells of processes, in `/proc`.

use std::fs::{self, File};
use std::io::{self, Read};
use std::os::unix::fs::MetadataExt;
use std::path::PathBuf;

pub struct Processes(PathBuf);

/// A process that runs.
#[derive(Debug, PartialEq, Eq)]
pub struct Process {
    /// In ticks since the computer was started. With the id it tells one process from all others.
    pub start: u64,
    /// It was started to print one answer and end.
    pub is_printing: bool,
}

impl Processes {
    /// `folder` is `/proc`, or stands for it in a test.
    pub fn new(folder: PathBuf) -> Processes {
        Processes(folder)
    }

    /// Who runs this program.
    pub fn user(&self) -> io::Result<u32> {
        fs::metadata(self.0.join("self")).map(|facts| facts.uid())
    }

    /// `None` when it has ended.
    pub fn find(&self, id: u32) -> Option<Process> {
        let folder = self.0.join(id.to_string());
        let start = start(&read(folder.join("stat"), 4096)?)?;
        // The arguments go no further: a question to Claude may be in them.
        let words = read(folder.join("cmdline"), 4 << 20)?;
        let is_printing = words.split(|byte| *byte == 0).any(|word| word == b"-p" || word == b"--print");
        Some(Process { start, is_printing })
    }
}

fn read(file: PathBuf, most: u64) -> Option<Vec<u8>> {
    let mut all = Vec::new();
    File::open(file).ok()?.take(most).read_to_end(&mut all).ok()?;
    Some(all)
}

/// The 22nd field. The second is the name of the command, in brackets, and may itself hold brackets, spaces and anything else.
/// One that has ended and that nobody has taken notice of runs no more.
fn start(stat: &[u8]) -> Option<u64> {
    let name_end = stat.iter().rposition(|byte| *byte == b')')?;
    let mut fields = std::str::from_utf8(&stat[name_end + 1..]).ok()?.split_ascii_whitespace();
    let state = fields.next()?;
    if matches!(state, "Z" | "X") { None } else { fields.nth(18)?.parse().ok() }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stat(name: &str, state: &str, start: &str) -> Vec<u8> {
        format!("7 ({name}) {state} 1 7 7 0 -1 4194304 1 2 3 4 5 6 7 8 20 0 1 0 {start} 1000 200 18446744073709551615").into_bytes()
    }

    #[test]
    fn finds_the_start_behind_any_name() {
        for name in ["claude", "a b", "a) S 1 2 3", "(((", ")", ""] {
            assert_eq!(start(&stat(name, "S", "123456")), Some(123456), "{name}");
        }
        let mut odd = stat("x", "R", "5");
        odd[3] = 0xFF;
        assert_eq!(start(&odd), Some(5));
    }

    #[test]
    fn what_has_ended_or_makes_no_sense_has_no_start() {
        for state in ["Z", "X"] {
            assert_eq!(start(&stat("claude", state, "5")), None);
        }
        for text in ["", "7 claude S", "7 (claude", "7 (claude)", "7 (claude) S 1 2", "7 (a) S 1 7 7 0 -1 4 1 2 3 4 5 6 7 8 20 0 1 0 -5 1"]
        {
            assert_eq!(start(text.as_bytes()), None, "{text}");
        }
    }
}
