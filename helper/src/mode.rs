//! What Claude tells at a word of the user and at the end of a turn: how the session works.

use crate::json;
use crate::notice::{Fields, plain, session};

/// Claude has no event for a change of the mode, so it is told when a mode has been worked in.
const EVENTS: [&str; 2] = ["\"UserPromptSubmit\"", "\"Stop\""];
/// What was before it is wanted, so of this nothing is told.
const PLANNING: &str = "\"plan\"";

/// Whose it is, and Claude's one word for the mode. All the rest stays here, above all what was said.
/// `None` for whatever is no such word of a session itself.
pub fn left(fields: &Fields) -> Option<String> {
    if !EVENTS.contains(&json::text(fields, "hook_event_name")?) {
        return None;
    }
    let (session, mode) = (session(fields)?, plain(fields, "permission_mode", 40, |sign| sign.is_ascii_alphabetic())?);
    // Not called `session_id`: a hub of before would take it for a turn that was stopped.
    (mode != PLANNING).then(|| format!("{{\"worked_in\":{session},\"mode\":{mode}}}"))
}

#[cfg(test)]
mod tests {
    use crate::notice::word;

    fn left(text: &str) -> Option<String> {
        word(text.as_bytes(), super::left)
    }

    fn told(event: &str, mode: &str) -> String {
        format!(r#"{{"session_id":"0b5e-a_1","cwd":"/w","permission_mode":{mode},"hook_event_name":"{event}","prompt":"a secret"}}"#)
    }

    /// The same bytes stand in the tests of the hub.
    #[test]
    fn only_whose_it_is_and_the_mode_are_left() {
        for event in ["UserPromptSubmit", "Stop"] {
            assert_eq!(left(&told(event, "\"auto\"")).unwrap(), r#"{"worked_in":"0b5e-a_1","mode":"auto"}"#);
        }
        let of_nobody_else = told("Stop", "\"acceptEdits\"").replace("\"cwd\"", "\"agent_id\":null,\"cwd\"");
        assert_eq!(left(&of_nobody_else).unwrap(), r#"{"worked_in":"0b5e-a_1","mode":"acceptEdits"}"#);
        assert_eq!(left(&told("Stop", &format!("\"{}\"", "a".repeat(40)))).unwrap().len(), 40 + 34);
    }

    #[test]
    fn whatever_is_no_such_word_is_nothing() {
        let long = format!("\"{}\"", "a".repeat(41));
        for mode in ["\"plan\"", "\"two words\"", "\"a\\\"b\"", "\"\"", "7", "null", "{\"a\":\"b\"}", &long] {
            assert_eq!(left(&told("Stop", mode)), None, "{mode}");
        }
        for event in ["SubagentStop", "PreToolUse", "StopFailure", ""] {
            assert_eq!(left(&told(event, "\"auto\"")), None, "{event}");
        }
        for text in [
            "",
            "junk",
            "{}",
            r#"{"session_id":"s","permission_mode":"auto"}"#,
            r#"{"hook_event_name":"Stop","session_id":"s"}"#,
            r#"{"hook_event_name":"Stop","permission_mode":"auto"}"#,
            r#"{"hook_event_name":"Stop","session_id":"a b","permission_mode":"auto"}"#,
            r#"{"hook_event_name":"Stop","session_id":"s","agent_id":"a1","permission_mode":"auto"}"#,
        ] {
            assert_eq!(left(text), None, "{text}");
        }
    }
}
