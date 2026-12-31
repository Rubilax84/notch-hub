//! What Claude starts to tell something that asks nothing: brings the helper what is left of it, and waits for no answer.

use crate::folder::Folder;
use crate::frame::{Frame, Kind, NOBODY};
use crate::json;
use crate::process::Processes;
use std::io::Read;
use std::path::Path;
use std::sync::mpsc::channel;
use std::thread;
use std::time::Duration;

const MOST: u64 = 1_048_576;
/// A helper that listens takes it at once.
const PATIENCE: Duration = Duration::from_millis(300);

/// What Claude has told its hook, field by field.
pub type Fields<'a> = [(&'a [u8], &'a [u8])];

/// `left` makes of what was told the few words that may go out. `None` where nothing was told.
pub fn tell(input: impl Read, home: &Path, processes: &dyn Processes, left: impl Fn(&Fields) -> Option<String>) -> Option<()> {
    let word = Frame::new(Kind::Notice, NOBODY, word(input, left)?.into_bytes())?;
    let folder = Folder::open(home, processes).ok()?;
    let (tell, told) = channel();
    // On a thread of its own: neither connecting nor writing to one that does not listen ends by itself.
    thread::spawn(move || {
        let say = || {
            let mut stream = folder.connect().ok()?;
            word.write(&mut stream).ok()?;
            // The helper hangs up once it has read it. On a Mac it could not read from one that has left before.
            stream.read(&mut [0]).ok().map(drop)
        };
        let _ = tell.send(say());
    });
    told.recv_timeout(PATIENCE).ok()?
}

pub(crate) fn word(input: impl Read, left: impl Fn(&Fields) -> Option<String>) -> Option<String> {
    let mut all = Vec::new();
    input.take(MOST).read_to_end(&mut all).ok()?;
    left(&json::fields(&all)?)
}

/// Whose it is, with its quotation marks. `None` for a helper of the session: that goes on without it, and may work in a mode of its own.
pub(crate) fn session<'a>(fields: &Fields<'a>) -> Option<&'a str> {
    let is_own = json::value(fields, "agent_id").is_none_or(|id| id == b"null");
    is_own.then(|| plain(fields, "session_id", 100, |sign| sign.is_ascii_alphanumeric() || b"-_".contains(&sign)))?
}

/// With its quotation marks, where it has only such signs, and not too many. Any other text in its place is not passed on.
pub(crate) fn plain<'a>(fields: &Fields<'a>, name: &str, most: usize, is_allowed: impl Fn(u8) -> bool) -> Option<&'a str> {
    let text = json::text(fields, name)?;
    let bare = text[1..].strip_suffix('"')?;
    ((1..=most).contains(&bare.len()) && bare.bytes().all(is_allowed)).then_some(text)
}
