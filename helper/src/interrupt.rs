//! What Claude tells when a turn was broken off.

use crate::json;
use crate::notice::{Fields, session};

/// Whose turn it was, and whether the user did it. All the rest stays here, the reason among it.
/// `None` for whatever is no such end of a session's own turn.
pub fn left(fields: &Fields) -> Option<String> {
    if json::text(fields, "hook_event_name")? != "\"Interrupt\"" {
        return None;
    }
    let session = session(fields)?;
    // Claude says "user", "session" or "system". Whatever else stands there is not the user.
    let by = if json::text(fields, "source") == Some("\"user\"") { "user" } else { "other" };
    // Not called `session_id`: a hub of before would take it for a turn that an error has stopped.
    Some(format!("{{\"interrupted_in\":{session},\"by\":\"{by}\"}}"))
}

#[cfg(test)]
mod tests {
    use crate::notice::word;

    fn left(text: &str) -> Option<String> {
        word(text.as_bytes(), super::left)
    }

    /// The same bytes stand in the tests of the hub.
    #[test]
    fn only_whose_it_was_and_whether_the_user_did_it_are_left() {
        let told = r#"{"session_id":"0b5e-a_1","cwd":"/w","permission_mode":"default","hook_event_name":"Interrupt","source":"user","reason":"permission_denied","via":"terminal"}"#;
        assert_eq!(left(told).unwrap(), r#"{"interrupted_in":"0b5e-a_1","by":"user"}"#);
        assert_eq!(left(&told.replace("\"cwd\"", "\"agent_id\":null,\"cwd\"")).unwrap(), r#"{"interrupted_in":"0b5e-a_1","by":"user"}"#);
        for source in ["\"session\"", "\"system\"", "\"User\"", "\"users\"", "\"\"", "7", "null", "[\"user\"]"] {
            assert_eq!(left(&told.replace("\"user\"", source)).unwrap(), r#"{"interrupted_in":"0b5e-a_1","by":"other"}"#, "{source}");
        }
        assert_eq!(left(r#"{"hook_event_name":"Interrupt","session_id":"s"}"#).unwrap(), r#"{"interrupted_in":"s","by":"other"}"#);
    }

    #[test]
    fn whatever_is_no_such_end_is_nothing() {
        for told in [
            "",
            "{}",
            "junk",
            r#"{"hook_event_name":"Stop","session_id":"s","source":"user"}"#,
            r#"{"hook_event_name":"StopFailure","session_id":"s","source":"user"}"#,
            r#"{"session_id":"s","source":"user"}"#,
            r#"{"hook_event_name":"Interrupt","source":"user"}"#,
            r#"{"hook_event_name":"Interrupt","session_id":"a b","source":"user"}"#,
            r#"{"hook_event_name":"Interrupt","session_id":"s","agent_id":"a1","source":"user"}"#,
        ] {
            assert_eq!(left(told), None, "{told}");
        }
    }
}
