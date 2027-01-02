//! What the lines of a rollout tell of its turns, each by its beginning alone: `Sources/CodexAdapter/RolloutTurns.swift` reads the same on the Mac.

use crate::bytes::{behind, place, word};
use std::ops::Range;

#[derive(Default)]
pub struct Turns {
    pub is_working: bool,
    /// Since when it works or rests, as a text of JSON.
    pub since: Option<String>,
    /// When something that the agent had asked to be done was last over, or refused, as a text of JSON.
    pub result: Option<String>,
    /// Where the line stands that says that the last turn is over. `None` while one goes on, and for one that the user has broken off.
    pub end: Option<Range<u64>>,
}

impl Turns {
    /// The file has been written anew, and is read from its first line. When it was last changed stays until a line tells.
    pub fn start_over(&mut self) {
        *self = Turns { since: self.since.take(), ..Turns::default() };
    }

    pub fn take(&mut self, line: &[u8], stands: Range<u64>) {
        let Some((kind_of_line, kind)) = kinds(line) else { return };
        let time = || {
            let time = behind(line, br#"{"timestamp":""#).and_then(word).and_then(|time| std::str::from_utf8(time).ok());
            time.map(|time| format!("\"{time}\""))
        };
        if kind_of_line.ends_with(br#""type":"response_item"#) && kind.ends_with(b"_output") {
            self.result = time().or(self.result.take());
        }
        if !kind_of_line.ends_with(br#""type":"event_msg"#) {
            return;
        }
        (self.is_working, self.end) = match kind {
            b"task_started" | b"turn_started" => (true, None),
            b"task_complete" | b"turn_complete" => (false, Some(stands)),
            b"turn_aborted" => (false, None),
            _ => return,
        };
        self.since = time().or(self.since.take());
    }
}

/// What stands before the kind of the payload, up to the kind of the line, and that kind. Looked for once: a long session has very many lines.
fn kinds(line: &[u8]) -> Option<(&[u8], &[u8])> {
    const MARK: &[u8; 21] = br#"","payload":{"type":""#;
    let start = place(line, MARK)?;
    Some((&line[..start], word(&line[start + MARK.len()..])?))
}
