//! The file in which Codex writes down a session, one JSON object to a line: `Sources/CodexAdapter/Rollout.swift` reads the same on the Mac.
//! The conversation is in it too: of each line only the beginning is looked at, which tells its kind, and nothing of the rest is kept or passed on.

use crate::json;
use std::fs::File;
use std::io::{self, BufRead, BufReader, Read, Seek, SeekFrom};
use std::path::Path;

const MOST_HEAD: u64 = 1_048_576;
const CHUNK: usize = 262_144;
/// The time and the kind of a line stand well within this.
const BEGINNING: usize = 256;
/// A path of 4096 letters, each written as `\u0000`.
const LONGEST: usize = 6 * 4096 + 2;

/// What the first line says, each a text as it was written there.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Head {
    pub id: String,
    pub folder: String,
    /// Who has started it, where that is a word. For a session that another one has started it is not.
    pub source: Option<String>,
}

#[derive(Default)]
pub struct Rollout {
    pub head: Option<Head>,
    /// The first line is still being written.
    pub is_just_begun: bool,
    pub is_working: bool,
    /// Since when it works or rests, as a text of JSON.
    pub since: Option<String>,
    offset: u64,
    /// The beginning of the line that is not finished yet.
    line: Vec<u8>,
}

impl Rollout {
    /// Takes in what has been written since the last time.
    pub fn read_on(&mut self, file: &Path) -> io::Result<()> {
        let mut file = File::open(file)?;
        let end = file.metadata()?.len();
        if self.offset == end && end > 0 {
            return Ok(());
        }
        if self.head.is_none() {
            self.read_head(&mut file)?;
        }
        if end < self.offset {
            (self.offset, self.is_working) = (0, false); // written anew
            self.line.clear();
        }
        file.seek(SeekFrom::Start(self.offset))?;
        // Piece by piece: a long session has hundreds of megabytes.
        let mut reader = BufReader::with_capacity(CHUNK, file);
        loop {
            let piece = reader.fill_buf()?;
            let size = piece.len();
            if size == 0 {
                return Ok(());
            }
            self.take(piece);
            self.offset += size as u64;
            reader.consume(size);
        }
    }

    fn read_head(&mut self, file: &mut File) -> io::Result<()> {
        let mut line = Vec::new();
        BufReader::new(file).take(MOST_HEAD).read_until(b'\n', &mut line)?;
        let is_whole = line.pop_if(|last| *last == b'\n').is_some();
        self.is_just_begun = !is_whole && (line.len() as u64) < MOST_HEAD;
        if is_whole && let Some((head, since)) = Head::read(&line) {
            (self.head, self.since) = (Some(head), since);
        }
        Ok(())
    }

    fn take(&mut self, mut piece: &[u8]) {
        while let Some(end) = line_end(piece) {
            self.begin(&piece[..end - 1]);
            self.finish_line();
            piece = &piece[end..];
        }
        self.begin(piece);
    }

    fn begin(&mut self, part: &[u8]) {
        let room = BEGINNING - self.line.len();
        self.line.extend(&part[..part.len().min(room)]);
    }

    /// Within a text every quotation mark has a backslash before it, so nothing that was said can look like this.
    fn finish_line(&mut self) {
        let line = std::mem::take(&mut self.line);
        self.is_working = match word_after(&line, br#""type":"event_msg","payload":{"type":""#) {
            Some(b"task_started" | b"turn_started") => true,
            Some(b"task_complete" | b"turn_complete" | b"turn_aborted") => false,
            _ => return,
        };
        let time = word_after(&line, br#"{"timestamp":""#).and_then(|time| std::str::from_utf8(time).ok());
        if let Some(time) = time {
            self.since = Some(format!("\"{time}\""));
        }
    }
}

impl Head {
    /// With the time of the line.
    fn read(line: &[u8]) -> Option<(Head, Option<String>)> {
        let line = json::fields(line)?;
        let payload = json::fields(json::value(&line, "payload")?)?;
        let text = |name| json::text(&payload, name).filter(|text| text.len() <= LONGEST).map(str::to_owned);
        let head = Head { id: text("id")?, folder: text("cwd")?, source: text("source") };
        let since = json::text(&line, "timestamp").filter(|time| time.len() <= BEGINNING).map(str::to_owned);
        (json::text(&line, "type")? == "\"session_meta\"").then_some((head, since))
    }
}

/// Behind the first line that ends in this. A session has millions of letters: this looks at many at once.
fn line_end(piece: &[u8]) -> Option<usize> {
    let mut rest = piece;
    let end = rest.skip_until(b'\n').unwrap_or(0);
    piece[..end].ends_with(b"\n").then_some(end)
}

/// What stands between this and the next quotation mark.
fn word_after<'a>(line: &'a [u8], mark: &[u8]) -> Option<&'a [u8]> {
    let start = line.windows(mark.len()).position(|part| part == mark)? + mark.len();
    let length = line[start..].iter().position(|byte| *byte == b'"')?;
    Some(&line[start..start + length])
}
