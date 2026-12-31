//! What Claude tells when a turn has ended by an error.

use crate::json;
use crate::notice::{Fields, plain, session};

/// Whose turn it was, and Claude's one word for the error. All the rest stays here, above all what was said.
/// `None` for whatever is no such end of a session's own turn.
pub fn left(fields: &Fields) -> Option<String> {
    if json::text(fields, "hook_event_name")? != "\"StopFailure\"" {
        return None;
    }
    let session = session(fields)?;
    let error = plain(fields, "error", 40, |sign| sign.is_ascii_lowercase() || sign.is_ascii_digit() || sign == b'_');
    let error = error.map(|word| format!(",\"error\":{word}")).unwrap_or_default();
    Some(format!("{{\"session_id\":{session}{error}}}"))
}

#[cfg(test)]
mod tests {
    use crate::notice::word;

    fn left(text: &str) -> Option<String> {
        word(text.as_bytes(), super::left)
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
