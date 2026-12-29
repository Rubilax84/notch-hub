//! What Claude Code starts when it wants to ask: carries the question to the helper and the answer back.
//! Any doubt gives `None`. Then nothing is printed, and Claude's own question decides.

use crate::folder::Folder;
use crate::frame::{Frame, Kind, NOBODY};
use crate::process::Processes;
use std::ffi::OsString;
use std::io::Read;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::sync::mpsc::channel;
use std::thread;
use std::time::Duration;

const MOST: u64 = 1_048_576;
/// Longer than a card stands on the Mac, so that it is the hub that ends a request.
pub const PATIENCE: Duration = Duration::from_secs(70);
/// Which login and which client asks. Nothing else of the environment is told.
const PASSED_ON: [&str; 2] = ["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_ENTRYPOINT"];

pub fn ask(
    input: impl Read,
    home: &Path,
    processes: &dyn Processes,
    variable: impl Fn(&str) -> Option<OsString>,
    patience: Duration,
) -> Option<Vec<u8>> {
    let request = Frame::new(Kind::Request, NOBODY, request(input, variable)?)?;
    let folder = Folder::open(home, processes).ok()?;
    let (tell, told) = channel();
    // On a thread of its own: neither connecting nor writing to one that does not listen ends by itself.
    thread::spawn(move || {
        let answer = || {
            let mut stream = folder.connect().ok()?;
            request.write(&mut stream).ok()?;
            Frame::read(&mut stream).ok()?.filter(|frame| frame.kind == Kind::Answer).map(|frame| frame.payload)
        };
        let _ = tell.send(answer());
    });
    told.recv_timeout(patience).ok()?
}

/// The labels, an empty one, and what Claude has said, as it was found. Half of it must not be asked about.
fn request(input: impl Read, variable: impl Fn(&str) -> Option<OsString>) -> Option<Vec<u8>> {
    let mut all = Vec::new();
    for name in PASSED_ON {
        if let Some(value) = variable(name) {
            all.extend([name.as_bytes(), b"=", value.as_bytes(), b"\0"].concat());
        }
    }
    all.push(0);
    let labels = all.len();
    input.take(MOST + 1).read_to_end(&mut all).ok()?;
    (1..=MOST as usize).contains(&(all.len() - labels)).then_some(all)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn labels(name: &str) -> Option<OsString> {
        match name {
            "CLAUDE_CONFIG_DIR" => Some("/home/dev/.claude-work".into()),
            "CLAUDE_CODE_ENTRYPOINT" => Some("cli".into()),
            _ => panic!("{name} is nobody's business"),
        }
    }

    /// The same bytes stand in the tests of the hub.
    #[test]
    fn says_who_asks_before_what() {
        assert_eq!(request(&b"{}"[..], labels).unwrap(), b"CLAUDE_CONFIG_DIR=/home/dev/.claude-work\0CLAUDE_CODE_ENTRYPOINT=cli\0\0{}");
        assert_eq!(request(&b"{}"[..], |_| None).unwrap(), b"\0{}");
    }

    #[test]
    fn nothing_and_too_much_are_not_asked_about() {
        assert_eq!(request(&b""[..], labels), None);
        assert_eq!(request(&vec![b'a'; MOST as usize][..], |_| None).unwrap().len(), MOST as usize + 1);
        assert_eq!(request(&vec![b'a'; MOST as usize + 1][..], |_| None), None);
    }
}
