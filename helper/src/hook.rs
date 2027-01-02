//! What an agent starts when it wants to ask: carries the question to the helper and the answer back.
//! Any doubt gives `None`. Then nothing is printed, and the agent's own question decides.

use crate::folder::Folder;
use crate::frame::{Frame, Kind, NOBODY};
use crate::links;
use crate::process::Processes;
use crate::review;
use std::ffi::OsString;
use std::io::Read;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::sync::mpsc::channel;
use std::thread;
use std::time::Duration;

const MOST: u64 = 1_048_576;

/// Who asks.
pub struct Agent {
    /// The label that tells it from Claude. It is said on the command line alone, which the settings of a project cannot reach.
    pub label: Option<&'static str>,
    /// Which login and which client asks. Nothing else of the environment is told.
    pub passed_on: &'static [&'static str],
    /// Longer than a card stands on the Mac, so that it is the hub that ends a request, and shorter than the agent waits (`hooks.json`).
    pub patience: Duration,
    /// Whether the hub is told of that. Without a word it takes the hook for one of before, whose cards stand a minute.
    pub says_patience: bool,
    /// Whether the agent answers by itself what it has told its hook, here with the number of this user: then nobody is asked.
    pub answers_itself: fn(&[u8], u32) -> bool,
}

pub const CLAUDE: Agent = Agent {
    label: None,
    passed_on: &["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_ENTRYPOINT"],
    patience: Duration::from_secs(70),
    says_patience: false,
    answers_itself: |_, _| false,
};
/// Asks by itself only once the hook has ended.
pub const CODEX: Agent = Agent {
    label: Some("NOTCH_AGENT=codex"),
    passed_on: &[],
    patience: Duration::from_secs(25),
    says_patience: false,
    answers_itself: review::is_codex,
};

/// Claude, where the line in its plugin says how many seconds to wait. The time belongs to that line and not to this program: a session that began
/// before the helper was replaced goes on with the old line, and Claude ends its hook by the old limit.
pub fn claude_waiting(seconds: u64) -> Agent {
    Agent { patience: Duration::from_secs(seconds), says_patience: true, ..CLAUDE }
}

const PATIENCE: &[u8] = b"NOTCH_PATIENCE=";

/// For a hub that does not know this label, and refuses whatever it does not know. It has to be the first of those that are left.
fn without(label: &[u8], mut request: Vec<u8>) -> Vec<u8> {
    if request.starts_with(label)
        && let Some(end) = request.iter().position(|&byte| byte == 0)
    {
        request.drain(..=end);
    }
    request
}

pub fn without_links(request: Vec<u8>) -> Vec<u8> {
    without(links::LABEL, request)
}

/// Neither did the hubs before that know of links.
pub fn without_patience(request: Vec<u8>) -> Vec<u8> {
    without(PATIENCE, without_links(request))
}

/// With where the files lead that it names, before all other labels: `without_links`.
fn with_links(request: Vec<u8>, home: &Path) -> Vec<u8> {
    let told = links::told(said(&request), home);
    if told.is_empty() { request } else { [links::LABEL, told.as_bytes(), b"\0", &request].concat() }
}

/// What the agent has said: behind the labels, which end with an empty one.
fn said(request: &[u8]) -> &[u8] {
    &request[request.windows(2).position(|pair| pair == b"\0\0").map_or(1, |end| end + 2)..]
}

pub fn ask(
    input: impl Read,
    home: &Path,
    processes: &dyn Processes,
    agent: &Agent,
    variable: impl Fn(&str) -> Option<OsString>,
) -> Option<Vec<u8>> {
    let (request, home) = (request(input, agent, variable)?, home.to_owned());
    let (folder, user, answers_itself) = (Folder::open(&home, processes).ok()?, processes.user().ok()?, agent.answers_itself);
    let (tell, told) = channel();
    // On a thread of its own: neither connecting nor writing to one that does not listen ends by itself, nor a look at a disk that is gone.
    thread::spawn(move || {
        let answer = || {
            if answers_itself(said(&request), user) {
                return None;
            }
            let request = Frame::new(Kind::Request, NOBODY, with_links(request, &home))?;
            let mut stream = folder.connect().ok()?;
            request.write(&mut stream).ok()?;
            Frame::read(&mut stream).ok()?.filter(|frame| frame.kind == Kind::Answer).map(|frame| frame.payload)
        };
        let _ = tell.send(answer());
    });
    told.recv_timeout(agent.patience).ok()?
}

/// The labels, an empty one, and what the agent has said, as it was found. Half of it must not be asked about.
fn request(input: impl Read, agent: &Agent, variable: impl Fn(&str) -> Option<OsString>) -> Option<Vec<u8>> {
    let mut all = Vec::new();
    if agent.says_patience {
        // The first of all: `without_patience`.
        all.extend([PATIENCE, agent.patience.as_secs().to_string().as_bytes(), b"\0"].concat());
    }
    if let Some(label) = agent.label {
        all.extend([label.as_bytes(), b"\0"].concat());
    }
    for name in agent.passed_on {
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
        assert_eq!(
            request(&b"{}"[..], &CLAUDE, labels).unwrap(),
            b"CLAUDE_CONFIG_DIR=/home/dev/.claude-work\0CLAUDE_CODE_ENTRYPOINT=cli\0\0{}"
        );
        assert_eq!(request(&b"{}"[..], &CLAUDE, |_| None).unwrap(), b"\0{}");
        assert_eq!(request(&b"{}"[..], &CODEX, |name| panic!("{name} is nobody's business")).unwrap(), b"NOTCH_AGENT=codex\0\0{}");
    }

    #[test]
    fn says_how_long_it_waits_where_its_line_does() {
        let told = request(&b"{}"[..], &claude_waiting(670), labels).unwrap();
        assert_eq!(told, b"NOTCH_PATIENCE=670\0CLAUDE_CONFIG_DIR=/home/dev/.claude-work\0CLAUDE_CODE_ENTRYPOINT=cli\0\0{}");
        let untold = request(&b"{}"[..], &CLAUDE, labels).unwrap();
        assert_eq!(without_patience(told), untold);
        assert_eq!(without_patience(untold.clone()), untold, "nothing else is taken away");
        assert_eq!(without_patience(b"NOTCH_PATIENCE=670".to_vec()), b"NOTCH_PATIENCE=670", "that is no request of ours");
        assert_eq!(claude_waiting(670).patience, Duration::from_secs(670));
    }

    /// The first of all, so that it can be taken away again for a hub that does not know it.
    #[test]
    fn says_of_each_file_where_it_leads() {
        let said = &br#"{"cwd":"/nowhere","tool_name":"Write","tool_input":{"file_path":"a"}}"#[..];
        for agent in [&CLAUDE, &CODEX, &claude_waiting(670)] {
            let untold = request(said, agent, |_| None).unwrap();
            let told = with_links(untold.clone(), Path::new("/home/dev"));
            assert_eq!(told, [&b"NOTCH_LINKS=a\x1e\0"[..], &untold].concat());
            assert_eq!(without_links(told.clone()), untold);
            assert_eq!(without_patience(told), without_patience(untold));
        }
        let command = request(&b"{}"[..], &CLAUDE, labels).unwrap();
        assert_eq!(with_links(command.clone(), Path::new("/")), command, "it names none");
    }

    #[test]
    fn nothing_and_too_much_are_not_asked_about() {
        assert_eq!(request(&b""[..], &CLAUDE, labels), None);
        assert_eq!(request(&vec![b'a'; MOST as usize][..], &CLAUDE, |_| None).unwrap().len(), MOST as usize + 1);
        assert_eq!(request(&vec![b'a'; MOST as usize + 1][..], &CLAUDE, |_| None), None);
    }
}
