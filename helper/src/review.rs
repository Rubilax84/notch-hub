//! Who answers what a turn of Codex asks leave for: the user, or a reviewer of Codex's own ("Approve for me"). Its hook is not told (0.180), but the
//! record of the session has it, in a line that each turn begins with: `Sources/CodexAdapter/TurnReviewer.swift` has the same rule for the Mac.
//! This never allows or denies anything: it only tells whether the hub has to be asked.

use crate::from_end;
use crate::json;

/// `said` is what Codex has told its hook. Only what is known for certain counts. With any doubt the user is asked.
pub fn is_codex(said: &[u8], user: u32) -> bool {
    reviewer(said, user).is_some_and(|word| word == "auto_review")
}

/// Of the turn that asks. A tool of a server may have a reviewer of its own, of which the record says nothing.
fn reviewer(said: &[u8], user: u32) -> Option<String> {
    let fields = json::fields(said)?;
    let (record, turn) = (once(&fields, "transcript_path")?, once(&fields, "turn_id")?);
    if once(&fields, "hook_event_name")? != "PermissionRequest" || once(&fields, "tool_name")?.starts_with("mcp__") {
        return None;
    }
    let last = from_end::last(&from_end::open(&record, user)?, br#""turn_context""#, context)?;
    (last.turn? == turn).then_some(last.reviewer)?
}

#[derive(Default)]
struct Context {
    turn: Option<String>,
    reviewer: Option<String>,
}

/// `None` for a line of another kind: what a tool was given may look like this one. One that cannot be read may be this one, and says nothing.
fn context(line: &[u8]) -> Option<Context> {
    let Some(fields) = json::fields(line) else { return Some(Context::default()) };
    match once(&fields, "type").as_deref() {
        Some("turn_context") => {}
        Some(_) => return None,
        None => return Some(Context::default()),
    }
    let payload = json::value(&fields, "payload").and_then(json::fields).unwrap_or_default();
    Some(Context { turn: once(&payload, "turn_id"), reviewer: once(&payload, "approvals_reviewer") })
}

/// What a text says. `None` also where it stands twice: nobody knows which of the two counts.
fn once(fields: &[(&[u8], &[u8])], name: &str) -> Option<String> {
    let is_one = fields.iter().filter(|(other, _)| *other == name.as_bytes()).count() == 1;
    is_one.then(|| json::plain(json::text(fields, name)?))?
}

/// The same cases stand in the tests of the hub.
#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::os::unix::fs::MetadataExt;

    /// As Codex 0.180 was seen to write it on 2027-01-02, with invented contents.
    fn turn(turn: &str, reviewer: &str) -> String {
        format!(
            r#"{{"timestamp":"2027-01-02T18:18:15.573Z","ordinal":5,"type":"turn_context","payload":{{"turn_id":"{turn}","root_turn_id":"{turn}","cwd":"/work","approval_policy":"on-request"{reviewer},"permission_profile":{{"type":"managed"}}}}}}"#
        )
    }

    const AUTO: &str = r#","approvals_reviewer":"auto_review""#;
    const USER: &str = r#","approvals_reviewer":"user""#;
    const CALL: &str =
        r#"{"ordinal":6,"type":"response_item","payload":{"type":"function_call","arguments":"{\"type\":\"turn_context\"}"}}"#;

    /// What the hook is told, with the path in the place of `RECORD`.
    const SAID: &str = r#"{"session_id":"s","turn_id":"t1","transcript_path":"RECORD","cwd":"/work","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"ls","turn_id":"t2"}}"#;

    fn is_settled(name: &str, lines: &[&str], said: &str) -> bool {
        let record = std::env::temp_dir().join(format!("review-{name}-{}.jsonl", std::process::id()));
        fs::write(&record, lines.join("\n") + "\n").unwrap();
        let user = fs::metadata(&record).unwrap().uid();
        let settled = is_codex(said.replace("RECORD", record.to_str().unwrap()).as_bytes(), user);
        fs::remove_file(&record).unwrap();
        settled
    }

    #[test]
    fn it_is_when_the_turn_that_asks_says_so() {
        assert!(is_settled("so", &[&turn("t1", AUTO), CALL], SAID));
        assert!(is_settled("so", &[&turn("t0", USER), &turn("t1", AUTO), CALL, CALL], SAID));
        assert!(is_settled("so", &[&turn("t1", AUTO)], &SAID.replace("Bash", "apply_patch")));
    }

    #[test]
    fn any_other_word_is_not() {
        for word in ["user", "guardian_subagent", "AUTO_REVIEW", "auto_review ", ""] {
            let other = turn("t1", &format!(r#","approvals_reviewer":"{word}""#));
            assert!(!is_settled("word", &[&other, CALL], SAID), "{word}");
            assert!(!is_settled("word", &[&turn("t1", AUTO), &other, CALL], SAID), "the later one counts: {word}");
        }
        for none in ["", r#","approvals_reviewer":null"#, &format!("{AUTO}{USER}"), &format!("{AUTO}{AUTO}")] {
            assert!(!is_settled("word", &[&turn("t1", none)], SAID), "{none}");
        }
    }

    #[test]
    fn that_of_another_turn_says_nothing() {
        for lines in [&[&turn("t0", AUTO), CALL][..], &[&turn("t1", AUTO), &turn("t2", AUTO)], &[CALL], &[""]] {
            assert!(!is_settled("turn", lines, SAID), "{lines:?}");
        }
    }

    #[test]
    fn only_a_line_of_that_kind_counts() {
        let tool = |given: &str| format!(r#"{{"type":"event_msg","payload":{{"type":"mcp_tool_call_end","arguments":{given}}}}}"#);
        assert!(!is_settled("kind", &[&turn("t1", USER), &tool(&turn("t1", AUTO))], SAID));
        assert!(is_settled("kind", &[&turn("t1", AUTO), &tool(&turn("t1", USER))], SAID));
        for line in [
            r#"{"type":"turn_context","turn_id":"t1","approvals_reviewer":"auto_review","payload":{}}"#,
            r#"{"type":"turn_context","turn_id":"t1","approvals_reviewer":"auto_review"}"#,
            r#"{"type":"turn_context","payload":["auto_review"]}"#,
        ] {
            assert!(!is_settled("kind", &[line], SAID), "{line}");
        }
    }

    #[test]
    fn one_that_cannot_be_read_may_be_the_one_that_counts() {
        let (good, other) = (turn("t1", AUTO), turn("t1", USER));
        let twice = other.replacen("\"type\"", "\"type\":\"event_msg\",\"type\"", 1);
        for bad in [&other[..other.len() - 3], &twice, r#"{"payload":{"x":"turn_context"}}"#] {
            assert!(!is_settled("bad", &[&good, bad], SAID), "{bad}");
        }
    }

    #[test]
    fn what_the_hook_is_told_has_to_be_certain() {
        let good = turn("t1", AUTO);
        for (from, to) in [
            ("Bash", "mcp__files__wipe"),
            ("PermissionRequest", "PreToolUse"),
            ("\"tool_name\":\"Bash\",", ""),
            ("\"turn_id\":\"t1\",", ""),
            ("\"turn_id\":\"t1\",", "\"turn_id\":\"t1\",\"turn_id\":\"t1\","),
            ("\"RECORD\"", "null"),
            ("\"hook_event_name\":\"PermissionRequest\",", ""),
            ("}}", "}"),
        ] {
            assert!(!is_settled("said", &[&good], &SAID.replace(from, to)), "{from} {to}");
        }
        assert!(!is_codex(SAID.replace("RECORD", "/none.jsonl").as_bytes(), 0));
    }
}
