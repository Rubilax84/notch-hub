//! What the helper tells of the sessions of Codex, and what it never does.

mod common;

use common::{Bridge, Running, Server, mode};
use notch_remote::codex::Codex;
use notch_remote::frame::{Frame, Kind, ROOM};
use notch_remote::process::Program;
use std::fs;
use std::io::Write;
use std::os::unix::fs::symlink;

const A: &str = ".codex/sessions/2026/12/28/rollout-a.jsonl";
const B: &str = ".codex/sessions/2026/12/28/rollout-b.jsonl";

fn head(id: &str, source: &str) -> String {
    let long = "long ".repeat(5000);
    format!(
        "{{\"timestamp\":\"2026-12-28T09:00:00.500Z\",\"type\":\"session_meta\",\"payload\":{{\"id\":\"{id}\",\"cwd\":\"/work/shop\",\"source\":{source},\"base_instructions\":{{\"text\":\"{long}\"}}}}}}\n"
    )
}

fn event(kind: &str, second: u32) -> String {
    format!(
        "{{\"timestamp\":\"2026-12-28T09:00:{second:02}.250Z\",\"ordinal\":1,\"type\":\"event_msg\",\"payload\":{{\"type\":\"{kind}\"}}}}\n"
    )
}

/// As it is told: who holds it, whether it works, and the rest as a text of JSON.
type Told = (u32, bool, String);

fn told(id: &str, since: &str, more: &str) -> String {
    format!("{{\"id\":\"{id}\",\"cwd\":\"/work/shop\",\"source\":\"cli\",\"since\":\"2026-12-28T09:00:{since}Z\"{more},\"command\":0}}")
}

fn read(list: &[u8]) -> (Vec<Program>, Vec<Told>) {
    let number = |bytes: &[u8]| bytes.iter().fold(0, |all, byte| all << 8 | u64::from(*byte));
    let (count, rest) = list.split_at(2);
    let (processes, mut rest) = rest.split_at(13 * number(count) as usize);
    let programs = processes.chunks(13).map(|entry| Program {
        id: number(&entry[..4]) as u32,
        has_terminal: entry[4] & 1 != 0,
        is_on_its_own: entry[4] & 2 != 0,
        started: Some(number(&entry[5..])).filter(|time| *time != 0),
        command: None,
    });
    let mut sessions = Vec::new();
    while !rest.is_empty() {
        let end = 9 + number(&rest[5..9]) as usize;
        sessions.push((number(&rest[..4]) as u32, rest[4] == 1, String::from_utf8(rest[9..end].to_vec()).unwrap()));
        rest = &rest[end..];
    }
    (programs.collect(), sessions)
}

fn list(server: &Server) -> (Vec<Program>, Vec<Told>) {
    read(&Codex::default().list(&*server.system()).unwrap())
}

fn append(server: &Server, file: &str, text: &str) {
    fs::OpenOptions::new().append(true).open(server.home().join(file)).unwrap().write_all(text.as_bytes()).unwrap();
}

/// The same bytes stand in the tests of the hub.
#[test]
fn a_list_looks_like_this() {
    let server = Server::new();
    fs::write(server.proc().join("stat"), "cpu 1 2\nbtime 1000\n").unwrap();
    server.runs(Running::codex(7));
    server.write(A, "{\"type\":\"session_meta\",\"payload\":{\"id\":\"s\",\"cwd\":\"/w\"}}\n");
    server.holds(7, &[A]);
    let expected = b"\0\x01\0\0\0\x07\x01\0\0\0\0\0\x10\x05\x90\0\0\0\x07\0\0\0\0\x21{\"id\":\"s\",\"cwd\":\"/w\",\"command\":0}";
    assert_eq!(Codex::default().list(&*server.system()).unwrap(), expected, "1000 s and 5000 ticks");
}

#[test]
fn a_session_is_known_by_the_file_its_process_holds() {
    let server = Server::new();
    server.write(A, head("s1", "\"cli\"") + &event("task_started", 5));
    server.write(B, head("s2", "\"cli\""));
    server.write(
        ".codex/session_index.jsonl",
        "{\"id\":\"s1\",\"thread_name\":\"First\"}\njunk\n{\"id\":\"s1\",\"thread_name\":\"Fix\\u202Etxt\"}\n{\"id\":\"s1\"}\n",
    );
    assert_eq!(list(&server), (vec![], vec![]), "nobody holds them");
    server.runs(Running::codex(7));
    server.holds(7, &[A, "notes"]);
    let (programs, sessions) = list(&server);
    assert_eq!(programs, [Program { id: 7, has_terminal: true, is_on_its_own: false, started: None, command: None }]);
    assert_eq!(sessions, [(7, true, told("s1", "05.250", ",\"title\":\"Fix\\u202Etxt\""))]);
}

/// Of what was said nothing goes to the Mac, and nothing that was said counts as an event.
#[test]
fn what_was_said_stays_there() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    let said = event("task_started", 9).trim_end().replace('"', "\\\"");
    let line = format!(
        "{{\"timestamp\":\"2026-12-28T09:00:05.000Z\",\"type\":\"response_item\",\"payload\":{{\"type\":\"message\",\"text\":\"SECRET {said}\"}}}}\n"
    );
    server.write(A, head("s1", "\"cli\"") + &line);
    let all = Codex::default().list(&*server.system()).unwrap();
    assert_eq!(read(&all).1, [(7, false, told("s1", "00.500", ""))]);
    for word in ["SECRET", "long"] {
        assert!(!String::from_utf8_lossy(&all).contains(word));
    }
}

#[test]
fn the_last_turn_tells() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    for (kind, is_working) in
        [("task_started", true), ("turn_started", true), ("task_complete", false), ("turn_complete", false), ("turn_aborted", false)]
    {
        let before = event(if is_working { "task_complete" } else { "task_started" }, 3);
        server.write(A, head("s1", "\"cli\"") + &before + &event(kind, 7) + &event("token_count", 9));
        assert_eq!(list(&server).1, [(7, is_working, told("s1", "07.250", ""))], "{kind}");
    }
}

/// What tells the hub that a question was answered in the terminal.
#[test]
fn the_last_result_and_the_latest_command_tell() {
    let server = Server::new();
    fs::write(server.proc().join("stat"), "btime 1000\n").unwrap();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    let result = |kind: &str, second: u32| event(kind, second).replace("event_msg", "response_item");
    let text = head("s1", "\"cli\"") + &event("task_started", 5);
    let field = |second: u32| format!(",\"result\":\"2026-12-28T09:00:{second:02}.250Z\"");
    server.write(A, text.clone() + &event("some_output", 6) + &result("message", 7) + &result("task_complete", 7));
    assert_eq!(list(&server).1, [(7, true, told("s1", "05.250", ""))]);
    server.write(A, text.clone() + &result("function_call_output", 8) + &result("custom_tool_call_output", 9));
    assert_eq!(list(&server).1, [(7, true, told("s1", "05.250", &field(9)))]);

    let mut codex = Codex::default();
    codex.list(&*server.system()).unwrap();
    server.write(A, text);
    assert_eq!(read(&codex.list(&*server.system()).unwrap()).1, [(7, true, told("s1", "05.250", ""))], "written anew");

    let child = |id, name, parent, group, start| Running { id, name, parent, group, terminal: 0, start, is_ours: true };
    let commands = || list(&server).1[0].2.rsplit_once(':').unwrap().1.to_owned();
    server.runs(child(20, "git", 7, 7, 9000)); // of Codex itself
    server.runs(child(21, "notch-remote", 7, 21, 9000)); // our hook
    server.runs(child(22, "zsh", 8, 22, 9000)); // of another
    assert_eq!(commands(), "0}");
    server.runs(child(23, "zsh", 7, 23, 7000));
    assert_eq!(commands(), "1070000}");
    server.runs(child(19, "sleep", 7, 19, 8000));
    assert_eq!(commands(), "1080000}", "the latest");
}

#[test]
fn reads_on_from_where_it_was_also_in_the_middle_of_a_line() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    server.write(A, head("s1", "\"cli\""));
    let mut codex = Codex::default();
    let mut works = || read(&codex.list(&*server.system()).unwrap()).1[0].1;
    assert!(!works());
    let line = event("task_started", 5).replace("}}", &format!(",\"text\":\"{}\"}}}}", "y".repeat(600_000)));
    append(&server, A, &line[..70]);
    assert!(!works());
    append(&server, A, line[70..].trim_end());
    assert!(!works(), "the line is not finished");
    append(&server, A, "\n");
    assert!(works());
    append(&server, A, &event("turn_aborted", 8));
    assert!(!works());
    append(&server, A, &event("task_started", 9));
    assert!(works());

    // What has been read is not read again: a change in the middle of it is not seen.
    let text = fs::read_to_string(server.home().join(A)).unwrap();
    fs::write(server.home().join(A), text.replace("task_started", "task_stopped")).unwrap();
    assert!(works());
    append(&server, A, &event("token_count", 10));
    assert!(works());
    server.write(A, head("s1", "\"cli\"")); // written anew
    assert!(!works());
}

/// A process that has let go of a file and takes it up again finds it read from its beginning: nothing is kept of what nobody holds.
#[test]
fn what_nobody_holds_is_forgotten() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.write(A, head("s1", "\"cli\"") + &event("task_started", 5));
    let mut codex = Codex::default();
    let mut sessions = |files: &[&str]| {
        server.holds(7, files);
        read(&codex.list(&*server.system()).unwrap()).1
    };
    assert_eq!(sessions(&[A]).len(), 1);
    assert_eq!(sessions(&[]), []);
    let text = fs::read_to_string(server.home().join(A)).unwrap();
    fs::write(server.home().join(A), text.replace("s1", "s2")).unwrap();
    assert_eq!(sessions(&[A]), [(7, true, told("s2", "05.250", ""))]);
}

#[test]
fn who_started_it_is_told_where_it_is_a_word() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    for (source, expected) in [("\"exec\"", ",\"source\":\"exec\""), ("{\"subagent\":{\"other\":\"x\"}}", ""), ("null", "")] {
        server.write(A, head("s1", source));
        let expected = format!("{{\"id\":\"s1\",\"cwd\":\"/work/shop\"{expected},\"since\":\"2026-12-28T09:00:00.500Z\",\"command\":0}}");
        assert_eq!(list(&server).1, [(7, false, expected)]);
    }
}

/// "Approve for me": Codex holds a session of its own beside the one it reviews. To the hub it is none, whatever version it has.
#[test]
fn the_reviewers_own_session_is_not_told() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A, B]);
    server.write(B, head("s2", "\"cli\""));
    for (source, is_told) in [
        ("{\"subagent\":{\"other\":\"guardian\"}}", false),
        ("{\"subagent\":{\"other\":\"Guardian\"}}", true),
        ("{\"subagent\":\"guardian\"}", true),
        ("{\"other\":\"guardian\"}", true),
        ("\"guardian\"", true),
    ] {
        server.write(A, head("s1", source) + &event("task_started", 5));
        let (programs, sessions) = list(&server);
        assert_eq!((programs.len(), sessions.len()), (1, if is_told { 2 } else { 1 }), "{source}");
        assert_eq!(sessions.last().unwrap().2, told("s2", "00.500", ""));
    }
}

/// As Codex 0.180 was seen to write it on 2027-01-02. `cause` is what stands for the kind of the error, `None` for a turn that came to its end.
fn over(cause: Option<&str>, second: u32, said: &str, words: &str) -> String {
    let error = cause.map(|cause| format!(",\"error\":{{\"message\":\"{words}\",\"codex_error_info\":{cause}}}")).unwrap_or_default();
    let times = ",\"started_at\":1798913997,\"completed_at\":1798913997,\"duration_ms\":123,\"time_to_first_token_ms\":21";
    event("task_complete", second).replace("}}", &format!(",\"turn_id\":\"t\",\"last_agent_message\":\"{said}\"{error}{times}}}}}"))
}

const TOO_MANY: &str = "{\"response_too_many_failed_attempts\":{\"http_status_code\":429}}";

/// The word that is told of this rollout. Of what was said nothing is.
fn stopped(server: &Server, text: &str) -> Option<String> {
    server.write(A, head("s1", "\"cli\"") + text);
    stopped_as_told(&list(server).1[0].2)
}

fn stopped_as_told(told: &str) -> Option<String> {
    assert!(!told.contains("SECRET"), "{told}");
    Some(told.split_once("\"stopped\":\"")?.1.split_once('"').unwrap().0.to_owned())
}

/// The words are those of the hub (`StopCause`): the same stand in its tests.
#[test]
fn an_error_that_has_ended_a_turn_has_its_word() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    for (cause, word) in [
        (TOO_MANY, "tooManyRequests"),
        ("\"usage_limit_exceeded\"", "tooManyRequests"),
        ("\"rate_limit_exceeded\"", "tooManyRequests"),
        ("{\"http_connection_failed\":{\"http_status_code\":429,\"more\":1}}", "tooManyRequests"),
        ("\"unauthorized\"", "signIn"),
        ("{\"http_connection_failed\":{\"http_status_code\":401}}", "signIn"),
        ("{\"http_connection_failed\":{\"http_status_code\":402}}", "billing"),
        ("\"internal_server_error\"", "other"),
        ("{\"http_connection_failed\":{\"http_status_code\":500}}", "other"),
        ("{\"response_stream_disconnected\":{\"http_status_code\":null}}", "other"),
        ("\"SECRET\"", "other"),
        ("null", "other"),
        ("", "other"),
        ("7", "other"),
    ] {
        assert_eq!(stopped(&server, &over(Some(cause), 20, "SECRET", "SECRET")).as_deref(), Some(word), "{cause}");
    }
    server.write(A, head("s1", "\"cli\"") + &over(Some(TOO_MANY), 20, "", ""));
    assert_eq!(list(&server).1, [(7, false, told("s1", "20.250", ",\"stopped\":\"tooManyRequests\""))]);
}

#[test]
fn a_turn_that_no_error_has_ended_has_none() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    let bad = over(Some(TOO_MANY), 20, "", "");
    let limit = event("error", 19).replace("}}", ",\"codex_error_info\":\"usage_limit_exceeded\"}}");
    for text in [
        "",
        &over(None, 20, "", ""),
        &event("turn_complete", 20),
        &(bad.clone() + &event("turn_aborted", 30)),
        &event("turn_aborted", 30).replace("}}", ",\"codex_error_info\":\"other\"}}"), // the user has ended it, whatever it says
        &(bad.clone() + &event("task_started", 30)),
        &(bad.clone() + &event("task_started", 30) + &over(None, 40, "", "")),
        &(limit + &event("task_complete", 20)), // Codex writes an error also where it goes on
    ] {
        assert_eq!(stopped(&server, text), None, "{text}");
    }
    assert!(stopped(&server, &(bad + &event("token_count", 30))).is_some());
    let behind = over(Some("null"), 20, "", "").replace(",\"started_at\"", ",\"after\":{\"http_status_code\":429},\"started_at\"");
    assert_eq!(stopped(&server, &behind).unwrap(), "other", "what stands behind the error is no part of it");
}

/// Wherever in what was said the part begins that is read, and however long it is.
#[test]
fn what_was_said_is_no_error() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    let said = ",\"codex_error_info\":\"usage_limit_exceeded\",\"http_status_code\":429}".replace('"', "\\\"");
    for size in 180..420 {
        assert_eq!(stopped(&server, &over(None, 20, &format!("{said}{}", "x".repeat(size)), "")), None, "{size}");
    }
    assert_eq!(stopped(&server, &over(Some("\"unauthorized\""), 20, &said, &said)).unwrap(), "signIn");
    let long = "y".repeat(700_000);
    assert_eq!(stopped(&server, &(over(None, 10, "", "") + &over(Some(TOO_MANY), 20, &long, &long))).unwrap(), "tooManyRequests");
}

/// Where a line stands is known however it has come: in parts, after others, in a file written anew.
#[test]
fn the_end_is_found_however_it_was_written() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    server.write(A, head("s1", "\"cli\""));
    let mut codex = Codex::default();
    let mut told = || read(&codex.list(&*server.system()).unwrap()).1.remove(0).2;
    let line = over(Some(TOO_MANY), 20, "", "");
    assert_eq!(stopped_as_told(&told()), None);
    for part in [&(event("token_count", 3) + &line[..300]), line[300..].trim_end()] {
        append(&server, A, part);
        assert_eq!(stopped_as_told(&told()), None, "the line is not finished");
    }
    append(&server, A, "\n");
    assert_eq!(stopped_as_told(&told()).unwrap(), "tooManyRequests");
    assert_eq!(stopped_as_told(&told()).unwrap(), "tooManyRequests", "for as long as nothing else is written");
    server.write(A, head("s1", "\"cli\""));
    assert_eq!(stopped_as_told(&told()), None);
    assert!(told().contains("09:00:20.250Z"), "until a line tells of another time");
    append(&server, A, &over(Some("\"unauthorized\""), 30, "", ""));
    assert_eq!(stopped_as_told(&told()).unwrap(), "signIn");
}

#[test]
fn another_format_is_told_as_unreadable_and_one_just_begun_not_at_all() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    let long = format!("{{\"type\":\"session_meta\",\"payload\":{{\"id\":\"s\",\"cwd\":\"{}\"}}}}\n", "a".repeat(6 * 4096 + 1));
    for text in [
        "junk\n",
        "{\"type\":\"session_meta\"}\n",
        "{\"type\":\"other\",\"payload\":{\"id\":\"a\",\"cwd\":\"/\"}}\n",
        "{\"type\":\"session_meta\",\"payload\":{\"id\":\"a\"}}\n",
        &long,
        &"x".repeat(1_048_576),
    ] {
        server.write(A, text);
        let mut codex = Codex::default();
        for _ in 0..2 {
            assert_eq!(read(&codex.list(&*server.system()).unwrap()).1, [(7, false, String::new())]);
        }
    }
    let mut codex = Codex::default();
    for text in ["", "{\"type\":\"session_meta\""] {
        server.write(A, text);
        assert_eq!(read(&codex.list(&*server.system()).unwrap()).1, []);
    }
    server.write(A, head("s1", "\"cli\""));
    assert_eq!(read(&codex.list(&*server.system()).unwrap()).1.len(), 1);
}

/// A long title is left out, and so is a file of titles that is no plain one. A later title is taken.
#[test]
fn a_title_is_taken_when_it_comes() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    server.write(A, head("s1", "\"cli\""));
    let index = server.home().join(".codex/session_index.jsonl");
    let mut codex = Codex::default();
    let mut title =
        || read(&codex.list(&*server.system()).unwrap()).1.remove(0).2.split_once("Z\"").unwrap().1.replace(",\"command\":0", "");
    assert_eq!(title(), "}");
    for (second, name) in [(1, "Later"), (2, "Last")] {
        server.write(".codex/session_index.jsonl", format!("{{\"id\":\"s1\",\"thread_name\":\"{name}\"}}"));
        fs::File::open(&index).unwrap().set_modified(std::time::UNIX_EPOCH + std::time::Duration::from_secs(second)).unwrap();
        assert_eq!(title(), format!(",\"title\":\"{name}\"}}"));
    }
    server.write("elsewhere", "{\"id\":\"s1\",\"thread_name\":\"x\"}");
    fs::remove_file(&index).unwrap();
    symlink(server.home().join("elsewhere"), &index).unwrap();
    assert_eq!(title(), "}");
    fs::remove_file(&index).unwrap();
    server.write(".codex/session_index.jsonl", format!("{{\"id\":\"s1\",\"thread_name\":\"{}\"}}", "a".repeat(4095)));
    assert_eq!(title(), "}");
}

#[test]
fn only_rollouts_of_this_user_that_are_plain_files() {
    let server = Server::new();
    server.runs(Running::codex(7));
    let good = "x/sessions/rollout-1.jsonl"; // in whatever folder Codex was told to use
    let link = ".codex/sessions/rollout-link.jsonl";
    let others =
        [".codex/sessions/notes.jsonl", ".codex/sessions/rollout-1.json", ".codex/rollout-1.jsonl", "sessions-old/rollout-1.jsonl"];
    for file in others.iter().chain([&good]) {
        server.write(file, head("s1", "\"cli\""));
    }
    fs::create_dir_all(server.home().join(".codex/sessions/rollout-d.jsonl")).unwrap();
    symlink(server.home().join(good), server.home().join(link)).unwrap();
    server.holds(7, &[&others[..], &[link, ".codex/sessions/rollout-d.jsonl", ".codex/sessions/rollout-gone.jsonl (deleted)"]].concat());
    assert_eq!(list(&server).1, []);
    server.holds(7, &[good]);
    assert_eq!(list(&server).1.len(), 1);
}

#[test]
fn tells_which_processes_there_are() {
    let server = Server::new();
    fs::write(server.proc().join("stat"), "cpu 1 2\nbtime 1000\nprocesses 5\n").unwrap();
    server.runs(Running { name: "systemd", ..Running::codex(800) });
    server.runs(Running { name: "bash", ..Running::codex(900) });
    let service = |id, parent| Running { parent, terminal: 0, start: 100, ..Running::codex(id) };
    for program in [service(30, 1), service(31, 0), service(32, 800), service(33, 900), service(34, 999), Running::codex(7)] {
        server.runs(program);
    }
    server.runs(Running { is_ours: false, ..Running::codex(40) });
    server.runs(Running { name: "codex-other", ..Running::codex(41) });
    server.runs(Running { name: "node", ..Running::codex(42) });
    let told: Vec<_> = list(&server)
        .0
        .into_iter()
        .map(|program| (program.id, program.has_terminal, program.is_on_its_own, program.started.unwrap()))
        .collect();
    let service = |id, is_on_its_own| (id, false, is_on_its_own, 1_001_000);
    assert_eq!(
        told,
        [(7, true, false, 1_050_000), service(30, true), service(31, true), service(32, true), service(33, false), service(34, false)]
    );
}

/// As with a program that keeps its memory to itself: that it has no sessions would be a guess.
#[test]
fn what_a_process_hides_is_told_as_unreadable() {
    let server = Server::new();
    server.write(A, head("s1", "\"cli\""));
    for id in [7, 8, 9] {
        server.runs(Running::codex(id));
        server.holds(id, &[A]);
    }
    mode(&server.proc().join("7/fd"), 0);
    fs::remove_dir_all(server.proc().join("9/fd")).unwrap(); // it has just ended
    let (programs, sessions) = list(&server);
    mode(&server.proc().join("7/fd"), 0o700);
    assert_eq!(programs.len(), 3);
    assert_eq!(sessions, [(7, false, String::new()), (8, false, told("s1", "00.500", ""))]);
}

/// A list that is empty because nothing could be read would say that all are over.
#[test]
fn not_knowing_is_no_list() {
    let server = Server::new();
    fs::remove_dir_all(server.proc()).unwrap();
    assert!(Codex::default().list(&*server.system()).is_err());
}

#[test]
fn a_list_has_its_limits() {
    let server = Server::new();
    let files: Vec<_> = (0..205).map(|number| format!(".codex/sessions/rollout-{number:03}.jsonl")).collect();
    let files: Vec<_> = files.iter().map(String::as_str).collect();
    for id in 1..=205 {
        server.runs(Running::codex(id));
    }
    files.iter().for_each(|file| server.write(file, head("s1", "\"cli\"")));
    server.holds(1, &files);
    let (programs, sessions) = list(&server);
    assert_eq!((programs.len(), sessions.len()), (200, 200));

    let large = format!("{{\"type\":\"session_meta\",\"payload\":{{\"id\":\"s\",\"cwd\":\"{}\"}}}}\n", "a".repeat(6 * 4096));
    files.iter().for_each(|file| server.write(file, &large));
    let all = Codex::default().list(&*server.system()).unwrap();
    assert!(all.len() <= ROOM - 8 && all.len() > ROOM - 8 - 25_000, "{}", all.len());
}

/// A hub that knows version 1 alone would hang up on a message that is new to it.
#[test]
fn only_a_hub_that_knows_them_is_told_of_them() {
    let server = Server::new();
    server.write(A, head("s1", "\"cli\""));
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    let mut first = server.helper(&["bridge", "1"]).spawn().unwrap();
    let mut output = first.stdout.take().unwrap();
    let mut heard = Vec::new();
    while heard.last() != Some(&Kind::Alive) {
        heard.push(Frame::read(&mut output).unwrap().unwrap().kind); // the sign of life comes after 5 s
    }
    assert_eq!(heard, [Kind::Hello, Kind::Sessions, Kind::Alive]);
    first.kill().unwrap();
    first.wait().unwrap();

    let second = Bridge::of(&server, server.helper(&["bridge", "2"]));
    let sessions = || read(&second.hub.next_list_of(Kind::HeldSessions)).1;
    assert_eq!(sessions(), [(7, false, told("s1", "00.500", ""))]);
    append(&server, A, &event("task_started", 5));
    assert_eq!(sessions(), [(7, true, told("s1", "05.250", ""))]);
    server.ends(7);
    assert_eq!(sessions(), []);
    drop(second);

    // A later hub is told of them as well.
    let third = Bridge::of(&server, server.helper(&["bridge", "3"]));
    assert_eq!(read(&third.hub.next_list_of(Kind::HeldSessions)).1, []);
}

/// As one that has gone on for days.
#[test]
fn a_long_session_is_read_to_its_end() {
    let server = Server::new();
    server.runs(Running::codex(7));
    server.holds(7, &[A]);
    server.write(A, head("s1", "\"cli\""));
    let line = format!("{{\"timestamp\":\"x\",\"type\":\"response_item\",\"payload\":\"{}\"}}\n", "a".repeat(1_000_000));
    let mut file = fs::OpenOptions::new().append(true).open(server.home().join(A)).unwrap();
    (0..200).for_each(|_| file.write_all(line.as_bytes()).unwrap());
    file.write_all(event("task_started", 5).as_bytes()).unwrap();
    assert_eq!(list(&server).1, [(7, true, told("s1", "05.250", ""))]);
}
