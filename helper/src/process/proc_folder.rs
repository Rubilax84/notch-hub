//! Linux tells of processes in `/proc`.

use super::{Process, Processes, Program, Programs, is_command, is_printing};
use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io::{self, Read};
use std::os::unix::fs::MetadataExt;
use std::path::PathBuf;

pub struct ProcFolder(PathBuf);

impl ProcFolder {
    /// `folder` is `/proc`, or stands for it in a test.
    pub fn new(folder: PathBuf) -> ProcFolder {
        ProcFolder(folder)
    }

    fn stat(&self, id: u32) -> Option<Vec<u8>> {
        read(self.0.join(id.to_string()).join("stat"), 4096)
    }

    /// When the computer was started, in seconds since 1970.
    fn boot(&self) -> Option<u64> {
        let all = read(self.0.join("stat"), 4 << 20)?;
        line(&all, "btime")?.trim().parse().ok()
    }

    /// Not the owner of its folder: that is root for a program that keeps its memory to itself.
    fn user_of(&self, id: u32) -> Option<u32> {
        let all = read(self.0.join(id.to_string()).join("status"), 65_536)?;
        line(&all, "Uid:")?.split_ascii_whitespace().nth(1)?.parse().ok()
    }

    /// Whether whoever has this id takes in what others have left behind.
    fn takes_in_orphans(&self, id: u32) -> bool {
        id <= 1 || self.stat(id).is_some_and(|stat| Stat::of(&stat).is_some_and(|stat| stat.name == b"systemd"))
    }
}

impl Processes for ProcFolder {
    fn user(&self) -> io::Result<u32> {
        fs::metadata(self.0.join("self")).map(|facts| facts.uid())
    }

    fn find(&self, id: u32) -> Option<Process> {
        let stat = self.stat(id)?;
        let words = read(self.0.join(id.to_string()).join("cmdline"), 4 << 20)?;
        Some(Process { start: Stat::of(&stat)?.start, is_printing: is_printing(words.split(|byte| *byte == 0)) })
    }
}

impl Programs for ProcFolder {
    fn running(&self, name: &str) -> io::Result<Vec<Program>> {
        /// `USER_HZ`: the same on every kind of processor this is built for.
        const TICK: u64 = 10;
        let (user, boot) = (self.user()?, self.boot());
        let time = |start: u64| boot.map(|boot| boot.saturating_mul(1000).saturating_add(start.saturating_mul(TICK)));
        let (mut found, mut commands) = (Vec::new(), BTreeMap::new());
        for entry in fs::read_dir(&self.0)? {
            let Some(id) = entry?.file_name().to_str().and_then(|name| name.parse().ok()) else { continue };
            // One that has ended meanwhile is none.
            let Some(all) = self.stat(id) else { continue };
            let Some(stat) = Stat::of(&all) else { continue };
            if is_command(id, stat.group, stat.name) {
                let latest = commands.entry(stat.parent).or_insert(0);
                *latest = stat.start.max(*latest);
            }
            if stat.name != name.as_bytes() || self.user_of(id) != Some(user) {
                continue;
            }
            found.push(Program {
                id,
                has_terminal: stat.terminal != 0,
                is_on_its_own: self.takes_in_orphans(stat.parent),
                started: time(stat.start),
                command: None,
            });
        }
        for program in &mut found {
            program.command = commands.get(&program.id).and_then(|start| time(*start));
        }
        found.sort_by_key(|program| program.id);
        Ok(found)
    }

    fn open_files(&self, id: u32) -> io::Result<Vec<PathBuf>> {
        let entries = fs::read_dir(self.0.join(id.to_string()).join("fd"))?;
        // One that has been closed meanwhile is none.
        Ok(entries.filter_map(|entry| fs::read_link(entry.ok()?.path()).ok()).collect())
    }
}

fn read(file: PathBuf, most: u64) -> Option<Vec<u8>> {
    let mut all = Vec::new();
    File::open(file).ok()?.take(most).read_to_end(&mut all).ok()?;
    Some(all)
}

/// The rest of the line that begins with this word.
fn line<'a>(all: &'a [u8], word: &str) -> Option<&'a str> {
    std::str::from_utf8(all.split(|byte| *byte == b'\n').find_map(|line| line.strip_prefix(word.as_bytes()))?).ok()
}

/// What `stat` tells of a process that has not ended.
#[derive(Debug, PartialEq, Eq)]
struct Stat<'a> {
    name: &'a [u8],
    parent: u32,
    group: u32,
    terminal: i32,
    /// In ticks since the computer was started.
    start: u64,
}

impl Stat<'_> {
    /// The second field is the name of the command, in brackets, and may itself hold brackets, spaces and anything else.
    /// One that has ended and that nobody has taken notice of runs no more.
    fn of(stat: &[u8]) -> Option<Stat<'_>> {
        let name_start = stat.iter().position(|byte| *byte == b'(')? + 1;
        let name_end = stat.iter().rposition(|byte| *byte == b')')?;
        let mut fields = std::str::from_utf8(&stat[name_end + 1..]).ok()?.split_ascii_whitespace();
        if matches!(fields.next()?, "Z" | "X") {
            return None;
        }
        Some(Stat {
            name: stat.get(name_start..name_end)?,
            parent: fields.next()?.parse().ok()?,
            group: fields.next()?.parse().ok()?,
            terminal: fields.nth(1)?.parse().ok()?, // the 7th
            start: fields.nth(14)?.parse().ok()?,   // the 22nd
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stat(name: &str, state: &str, start: &str) -> Vec<u8> {
        format!("7 ({name}) {state} 3 7 8 -34 -1 4194304 1 2 3 4 5 6 7 8 20 0 1 0 {start} 1000 200 18446744073709551615").into_bytes()
    }

    #[test]
    fn finds_the_facts_behind_any_name() {
        for name in ["claude", "a b", "a) S 1 2 3", "(((", ")", ""] {
            let expected = Stat { name: name.as_bytes(), parent: 3, group: 7, terminal: -34, start: 123456 };
            assert_eq!(Stat::of(&stat(name, "S", "123456")), Some(expected), "{name}");
        }
        let mut odd = stat("x", "R", "5");
        odd[3] = 0xFF;
        assert_eq!(Stat::of(&odd).unwrap().start, 5);
    }

    #[test]
    fn what_has_ended_or_makes_no_sense_tells_nothing() {
        for state in ["Z", "X"] {
            assert_eq!(Stat::of(&stat("claude", state, "5")), None);
        }
        for text in [
            "",
            "7 claude S",
            "7 (claude",
            "7 )claude( S",
            "7 (claude)",
            "7 (claude) S 1 2",
            "7 (a) S 1 7 7 0 -1 4 1 2 3 4 5 6 7 8 20 0 1 0 -5 1",
        ] {
            assert_eq!(Stat::of(text.as_bytes()), None, "{text}");
        }
    }
}
