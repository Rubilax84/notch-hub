//! What Claude starts when a turn has ended by an error: tells the helper whose turn it was, and waits for no answer.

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
/// A helper that listens takes it at once. Claude goes on meanwhile.
const PATIENCE: Duration = Duration::from_millis(300);

/// `None` where nothing was told.
pub fn tell(input: impl Read, home: &Path, processes: &dyn Processes) -> Option<()> {
    let word = Frame::new(Kind::Stopped, NOBODY, word(input)?)?;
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

/// Whose turn it was, and Claude's one word for the error. All the rest stays here, above all what was said.
/// `None` for whatever is no such end of a session's own turn.
fn word(input: impl Read) -> Option<Vec<u8>> {
    let mut all = Vec::new();
    input.take(MOST).read_to_end(&mut all).ok()?;
    let fields = json::fields(&all)?;
    let is_own = json::value(&fields, "agent_id").is_none_or(|id| id == b"null"); // a helper of the session: that goes on without it
    if json::text(&fields, "hook_event_name")? != "\"StopFailure\"" || !is_own {
        return None;
    }
    let session = plain(&fields, "session_id", 100, |sign| sign.is_ascii_alphanumeric() || b"-_".contains(&sign))?;
    // A text in the place of the word is not passed on.
    let error = plain(&fields, "error", 40, |sign| sign.is_ascii_lowercase() || sign.is_ascii_digit() || sign == b'_');
    let error = error.map(|word| format!(",\"error\":{word}")).unwrap_or_default();
    Some(format!("{{\"session_id\":{session}{error}}}").into_bytes())
}

/// With its quotation marks, where it has only such signs, and not too many.
fn plain<'a>(fields: &[(&[u8], &'a [u8])], name: &str, most: usize, is_allowed: impl Fn(u8) -> bool) -> Option<&'a str> {
    let text = json::text(fields, name)?;
    let bare = text[1..].strip_suffix('"')?;
    ((1..=most).contains(&bare.len()) && bare.bytes().all(is_allowed)).then_some(text)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn left(text: &str) -> Option<String> {
        word(text.as_bytes()).map(|word| String::from_utf8(word).unwrap())
    }

    /// The same bytes stand in the tests of the hub.
    #[test]
    fn only_whose_it_was_and_the_word_are_left() {
        let told = r#"{"session_id":"0b5e-a_1","cwd":"/w","hook_event_name":"StopFailure","error":"rate_limit","error_details":"429 Too Many","last_assistant_message":"API Error \"secret\""}"#;
        assert_eq!(left(told).unwrap(), r#"{"session_id":"0b5e-a_1","error":"rate_limit"}"#);
        assert_eq!(left(&told.replace("rate_limit", "a_new_1")).unwrap(), r#"{"session_id":"0b5e-a_1","error":"a_new_1"}"#);
        assert_eq!(
            left(&told.replace("\"cwd\"", "\"agent_id\":null,\"cwd\"")).unwrap(),
            r#"{"session_id":"0b5e-a_1","error":"rate_limit"}"#
        );
    }

    #[test]
    fn a_text_in_the_place_of_the_word_stays_here() {
        let long = format!("\"{}\"", "a".repeat(41));
        for word in ["\"Your balance is low\"", "\"a\\\"b\"", "\"\"", "7", "null", "{\"a\":\"b\"}", &long] {
            let told = format!(r#"{{"hook_event_name":"StopFailure","session_id":"s","error":{word}}}"#);
            assert_eq!(left(&told).unwrap(), r#"{"session_id":"s"}"#, "{word}");
        }
        assert_eq!(left(r#"{"hook_event_name":"StopFailure","session_id":"s"}"#).unwrap(), r#"{"session_id":"s"}"#);
    }

    #[test]
    fn whatever_is_no_such_end_is_nothing() {
        for told in [
            "",
            "{}",
            "junk",
            r#"{"hook_event_name":"Stop","session_id":"s"}"#,
            r#"{"session_id":"s","error":"rate_limit"}"#,
            r#"{"hook_event_name":"StopFailure","error":"rate_limit"}"#,
            r#"{"hook_event_name":"StopFailure","session_id":"a b"}"#,
            r#"{"hook_event_name":"StopFailure","session_id":""}"#,
            r#"{"hook_event_name":"StopFailure","session_id":"s","agent_id":"a1","error":"rate_limit"}"#,
        ] {
            assert_eq!(left(told), None, "{told}");
        }
    }
}
