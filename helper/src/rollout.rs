//! The file in which Codex writes down a session, one JSON object to a line: `Sources/CodexAdapter/Rollout.swift` reads the same on the Mac.
//! The conversation is in it too: of each line only the beginning is looked at, which tells its kind, and nothing of the rest is kept or passed on.

use crate::ending;
use crate::json;
use crate::lines::{BEGINNING, Lines};
use crate::turns::Turns;
use std::fs::File;
use std::io::{self, BufRead, BufReader, Read};
use std::path::Path;

const MOST_HEAD: u64 = 1_048_576;
/// A path of 4096 letters, each written as `\u0000`.
const LONGEST: usize = 6 * 4096 + 2;

/// What the first line says, each a text as it was written there.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Head {
    pub id: String,
    pub folder: String,
    /// Who has started it, where that is a word. For a session that another one has started it is not.
    pub source: Option<String>,
    /// Codex looks through the requests of another session in it ("Approve for me").
    pub is_reviewer: bool,
}

#[derive(Default)]
pub struct Rollout {
    pub head: Option<Head>,
    /// The first line is still being written.
    pub is_just_begun: bool,
    pub turns: Turns,
    /// Why an error has ended the last turn, in one word of ours. `None` while one goes on.
    pub stopped: Option<&'static str>,
    lines: Lines,
}

impl Rollout {
    /// Takes in what has been written since the last time.
    pub fn read_on(&mut self, file: &Path) -> io::Result<()> {
        let file = File::open(file)?;
        let end = file.metadata()?.len();
        if self.lines.offset() == end && end > 0 {
            return Ok(());
        }
        if self.head.is_none() {
            self.read_head(&file)?;
        }
        if end < self.lines.offset() {
            self.lines = Lines::default(); // written anew
            self.turns.start_over();
        }
        let read = self.lines.read_on(&file, |line, stands| self.turns.take(line, stands));
        self.stopped = self.turns.end.clone().and_then(|line| ending::cause(&file, line));
        read
    }

    fn read_head(&mut self, file: &File) -> io::Result<()> {
        let mut line = Vec::new();
        BufReader::new(file).take(MOST_HEAD).read_until(b'\n', &mut line)?;
        let is_whole = line.pop_if(|last| *last == b'\n').is_some();
        self.is_just_begun = !is_whole && (line.len() as u64) < MOST_HEAD;
        if is_whole && let Some((head, since)) = Head::read(&line) {
            (self.head, self.turns.since) = (Some(head), since);
        }
        Ok(())
    }
}

impl Head {
    /// With the time of the line.
    fn read(line: &[u8]) -> Option<(Head, Option<String>)> {
        let line = json::fields(line)?;
        let payload = json::fields(json::value(&line, "payload")?)?;
        let text = |name| json::text(&payload, name).filter(|text| text.len() <= LONGEST).map(str::to_owned);
        let is_reviewer = json::value(&payload, "source").and_then(helper) == Some("\"guardian\"");
        let head = Head { id: text("id")?, folder: text("cwd")?, source: text("source"), is_reviewer };
        let since = json::text(&line, "timestamp").filter(|time| time.len() <= BEGINNING).map(str::to_owned);
        (json::text(&line, "type")? == "\"session_meta\"").then_some((head, since))
    }
}

/// The name of what another session has started, where it has one: `{"subagent":{"other":"…"}}`.
fn helper(source: &[u8]) -> Option<&str> {
    json::text(&json::fields(json::value(&json::fields(source)?, "subagent")?)?, "other")
}
