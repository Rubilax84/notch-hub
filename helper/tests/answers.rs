//! The way of a question to the hub and of its answer back, with the helper and the hooks as real processes.

mod common;

use common::{Bridge, Server, eventually, mode, printed};
use notch_remote::frame::{Frame, Kind, NOBODY};
use notch_remote::hook;
use std::fs;
use std::io::{Read, Write};
use std::os::unix::fs::{MetadataExt, symlink};
use std::os::unix::net::{UnixListener, UnixStream};
use std::time::Duration;

#[test]
fn an_answer_comes_back_to_the_one_who_asked() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let hook = server.hook(b"{\"a\":\n1}");
    let (id, body) = bridge.hub.expect(Kind::Request);
    assert_eq!(body, b"CLAUDE_CODE_ENTRYPOINT=cli\0\0{\"a\":\n1}");
    bridge.hub.say(Kind::Answer, id, b"yes\nindeed");
    assert_eq!(printed(hook), "yes\nindeed");
    assert_eq!(bridge.hub.expect(Kind::Delivered).0, id);

    // Once is once, and an id that nobody has had is nobody's.
    for id in [id, NOBODY] {
        bridge.hub.say(Kind::Answer, id, b"yes");
        assert_eq!(bridge.hub.expect(Kind::NotOpen).0, id);
    }
}

#[test]
fn two_that_ask_the_same_each_get_their_own() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let first = server.hook(b"same");
    let (a, _) = bridge.hub.expect(Kind::Request);
    let second = server.hook(b"same");
    let (b, _) = bridge.hub.expect(Kind::Request);
    assert_ne!(a, b);
    bridge.hub.say(Kind::Answer, b, b"second");
    assert_eq!(bridge.hub.expect(Kind::Delivered).0, b);
    bridge.hub.say(Kind::Answer, a, b"first");
    assert_eq!((printed(first), printed(second)), ("first".into(), "second".into()));
}

#[test]
fn who_is_let_go_prints_nothing() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let hook = server.hook(b"x");
    let (id, _) = bridge.hub.expect(Kind::Request);
    bridge.hub.say(Kind::LetGo, NOBODY, b""); // nobody's: nothing happens
    bridge.hub.say(Kind::LetGo, id, b"");
    assert_eq!(printed(hook), "");
    bridge.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(bridge.hub.expect(Kind::NotOpen).0, id, "and of the one who was let go it is not said that it has left");
}

/// Whose request it is is said on the command line, and nothing of the environment goes with it.
#[test]
fn codex_asks_in_its_own_name() {
    let server = Server::new();
    for version in ["1", "2", "3", "4"] {
        let mut bridge = Bridge::of(&server, server.helper(&["bridge", version]));
        let mut hook = server.helper(&["hook", "codex"]).env("CLAUDE_CODE_ENTRYPOINT", "cli").env("NOTCH_AGENT", "x").spawn().unwrap();
        hook.stdin.take().unwrap().write_all(b"{}").unwrap();
        let (id, body) = bridge.hub.expect(Kind::Request);
        assert_eq!(body, b"NOTCH_AGENT=codex\0\0{}");
        bridge.hub.say(Kind::Answer, id, b"yes");
        assert_eq!(printed(hook), "yes");
        bridge.hub.hang_up();
        assert_eq!(bridge.code(), Some(0));
    }
}

/// "Approve for me": the hook is over without a word, and Codex goes on to its reviewer. The hub hears nothing of it.
#[test]
fn what_codex_reviews_itself_is_asked_of_nobody() {
    let server = Server::new();
    let mut bridge = Bridge::of(&server, server.helper(&["bridge", "4"]));
    let record = server.home().join("rollout-a.jsonl");
    let mut ask = |reviewer: &str, words: &[&str], is_asked: bool| {
        let line = format!(r#"{{"type":"turn_context","payload":{{"turn_id":"t","approvals_reviewer":"{reviewer}"}}}}"#);
        server.write("rollout-a.jsonl", line + "\n");
        let said = format!(
            r#"{{"turn_id":"t","transcript_path":"{}","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{{"command":"{reviewer}"}}}}"#,
            record.display()
        );
        let mut hook = server.helper(words).spawn().unwrap();
        hook.stdin.take().unwrap().write_all(said.as_bytes()).unwrap();
        if is_asked {
            let (id, body) = bridge.hub.expect(Kind::Request); // of the one before nothing was told
            assert!(body.ends_with(said.as_bytes()));
            bridge.hub.say(Kind::Answer, id, b"yes");
            assert_eq!(printed(hook), "yes");
            assert_eq!(bridge.hub.expect(Kind::Delivered).0, id);
        } else {
            assert_eq!(printed(hook), "");
        }
    };
    ask("auto_review", &["hook", "codex"], false);
    ask("user", &["hook", "codex"], true);
    ask("auto_review", &["hook"], true); // Claude has no such reviewer
}

/// As when the user says no in Claude's own window: the answer that comes afterwards is for nobody.
#[test]
fn the_hub_is_told_who_has_left() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let mut hook = server.hook(b"x");
    let (id, _) = bridge.hub.expect(Kind::Request);
    hook.kill().unwrap();
    hook.wait().unwrap();
    assert_eq!(bridge.hub.expect(Kind::Left).0, id);
    bridge.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(bridge.hub.expect(Kind::NotOpen).0, id);
}

#[test]
fn when_the_connection_ends_all_end_in_silence() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let hooks = [server.hook(b"a"), server.hook(b"b")];
    bridge.hub.expect(Kind::Request);
    bridge.hub.expect(Kind::Request);
    bridge.hub.hang_up();
    assert_eq!(bridge.code(), Some(0));
    assert_eq!(hooks.map(printed), ["", ""]);
    assert!(!server.socket().exists());
    assert_eq!(printed(server.hook(b"c")), "", "nobody is there");
}

#[test]
fn a_helper_that_is_killed_leaves_everybody_in_silence() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let hook = server.hook(b"a");
    bridge.hub.expect(Kind::Request);
    bridge.child.kill().unwrap();
    assert_eq!(printed(hook), "");
    assert!(server.socket().exists());
    assert_eq!(printed(server.hook(b"b")), "", "nobody listens to what is left of it");

    let mut next = Bridge::start(&server);
    let hook = server.hook(b"c");
    let (id, _) = next.hub.expect(Kind::Request);
    next.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(printed(hook), "yes");
}

/// Half of an answer must not be printed: Claude could take it for one.
#[test]
fn a_cut_answer_is_no_answer() {
    let whole = Frame::new(Kind::Answer, NOBODY, b"yes".to_vec()).unwrap().bytes();
    let other = Frame::new(Kind::Request, NOBODY, b"yes".to_vec()).unwrap().bytes();
    for (answer, expected) in [(&whole[..], "yes"), (&whole[..whole.len() - 1], ""), (&whole[..3], ""), (&other[..], ""), (b"", "")] {
        let server = Server::new();
        fs::create_dir(server.home().join(".notch-hub")).unwrap();
        mode(&server.home().join(".notch-hub"), 0o700);
        let listener = UnixListener::bind(server.socket()).unwrap();
        let hook = server.hook(b"x");
        let mut stream = listener.accept().unwrap().0;
        assert_eq!(Frame::read(&mut stream).unwrap().unwrap().kind, Kind::Request);
        stream.write_all(answer).unwrap();
        drop(stream);
        assert_eq!(printed(hook), expected);
    }
}

#[test]
fn nobody_asks_in_a_folder_that_others_could_reach_into() {
    let server = Server::new();
    let folder = server.home().join(".notch-hub");
    fs::create_dir(&folder).unwrap();
    let listener = UnixListener::bind(server.socket()).unwrap();
    listener.set_nonblocking(true).unwrap();
    for bad in [0o755, 0o710, 0o701, 0o770] {
        mode(&folder, bad);
        assert_eq!(printed(server.hook(b"x")), "");
        assert!(listener.accept().is_err(), "nobody came: {bad:o}");
        assert_eq!(server.helper(&["bridge", "1"]).output().unwrap().status.code(), Some(4));
    }
    // A link to a good one is no good one.
    mode(&folder, 0o700);
    let real = server.home().join("elsewhere");
    fs::rename(&folder, &real).unwrap();
    symlink(&real, &folder).unwrap();
    assert_eq!(printed(server.hook(b"x")), "");
    assert!(listener.accept().is_err());
    assert_eq!(server.helper(&["bridge", "1"]).output().unwrap().status.code(), Some(4));
    // Without knowing who we are nothing is certain.
    fs::remove_file(&folder).unwrap();
    fs::rename(&real, &folder).unwrap();
    fs::remove_dir(server.proc().join("self")).unwrap();
    assert_eq!(printed(server.hook(b"x")), "");
    assert!(listener.accept().is_err());
}

#[test]
fn the_place_is_closed_to_others() {
    let server = Server::new();
    let _bridge = Bridge::start(&server);
    let folder = fs::metadata(server.home().join(".notch-hub")).unwrap();
    assert_eq!(folder.mode() & 0o777, 0o700);
    assert_eq!(fs::metadata(server.socket()).unwrap().mode() & 0o777, 0o600);
    let names: Vec<_> = fs::read_dir(server.home().join(".notch-hub")).unwrap().map(|entry| entry.unwrap().file_name()).collect();
    assert_eq!(names, ["hook.sock"]);
}

#[test]
fn only_the_same_version_talks() {
    let server = Server::new();
    for (words, code) in [(&["bridge", "5"][..], 3), (&["bridge", "0"], 3), (&["bridge", ""], 3), (&["bridge", "11"], 3), (&["serve"], 2)] {
        let output = server.helper(words).output().unwrap();
        assert_eq!((output.status.code(), output.stdout.len()), (Some(code), 0), "{words:?}");
    }
    assert!(!server.home().join(".notch-hub").exists());
}

#[test]
fn what_is_too_large_or_empty_is_not_asked_about() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    assert_eq!(printed(server.hook(&vec![b'a'; 1_048_577])), "");
    assert_eq!(printed(server.hook(b"")), "");
    let hook = server.hook(&vec![b'a'; 1_048_576]);
    let (id, body) = bridge.hub.expect(Kind::Request);
    assert_eq!(body.len(), 1_048_576 + "CLAUDE_CODE_ENTRYPOINT=cli\0\0".len());
    bridge.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(printed(hook), "yes");
}

/// One says half of a sentence, one says something else than a question, one goes on talking.
#[test]
fn who_does_not_keep_to_the_rules_holds_up_nobody() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    let mut half = UnixStream::connect(server.socket()).unwrap();
    half.write_all(b"\0\0\0").unwrap();
    half.set_read_timeout(Some(Duration::from_secs(15))).unwrap(); // later all are hung up on, since nobody speaks for the hub
    let mut wrong = UnixStream::connect(server.socket()).unwrap();
    Frame::bare(Kind::Answer, NOBODY).write(&mut wrong).unwrap();
    assert_eq!(wrong.read(&mut [0]).unwrap(), 0);
    let mut talker = common::asker(&server);
    let (id, _) = bridge.hub.expect(Kind::Request);
    talker.write_all(b"more").unwrap();
    assert_eq!(bridge.hub.expect(Kind::Left).0, id);

    let hook = server.hook(b"x");
    let (id, _) = bridge.hub.expect(Kind::Request);
    bridge.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(printed(hook), "yes");
    assert_eq!(half.read(&mut [0]).unwrap(), 0, "it had its time");
}

#[test]
fn more_than_enough_are_turned_away() {
    let server = Server::new();
    let bridge = Bridge::start(&server);
    let mut askers: Vec<_> = (0..32).map(|_| common::asker(&server)).collect();
    for _ in 0..32 {
        bridge.hub.expect(Kind::Request);
    }
    assert_eq!(printed(server.hook(b"x")), "");
    askers.pop();
    bridge.hub.expect(Kind::Left);
    // It is free once its thread is gone.
    eventually("a seat", || {
        let mut one = UnixStream::connect(server.socket()).unwrap();
        one.set_read_timeout(Some(Duration::from_millis(200))).unwrap();
        Frame::new(Kind::Request, NOBODY, b"\0x".to_vec()).unwrap().write(&mut one).is_ok() && one.read(&mut [0]).is_err()
    });
    bridge.hub.expect(Kind::Request);
}

#[test]
fn a_hub_that_talks_nonsense_is_left() {
    for nonsense in [&b"\0\0\0\0"[..], b"\xff\xff\xff\xff", &Frame::bare(Kind::Hello, NOBODY).bytes(), b"GET / HTTP/1.1\r\n\r\n....."] {
        let server = Server::new();
        let mut bridge = Bridge::start(&server);
        let hook = server.hook(b"x");
        bridge.hub.expect(Kind::Request);
        bridge.hub.say_raw(nonsense);
        assert_eq!(bridge.code(), Some(0));
        assert_eq!(printed(hook), "");
    }
}

/// By the line of the plugin, and only to a hub that knows the label: an earlier one refuses whatever it does not know.
#[test]
fn a_hook_says_how_long_it_waits() {
    let server = Server::new();
    let (told, untold) = (&b"NOTCH_PATIENCE=670\0\0{}"[..], &b"\0{}"[..]);
    let cases: [(&str, &[&str], &[u8]); 6] = [
        ("3", &["hook", "--patience", "670"], told),
        ("2", &["hook", "--patience", "670"], untold),
        ("1", &["hook", "--patience", "670"], untold),
        ("3", &["hook"], untold), // a session with the line of before, and a project that sets the variable
        ("3", &["hook", "--patience", "long"], untold),
        ("3", &["hook", "codex"], b"NOTCH_AGENT=codex\0\0{}"),
    ];
    for (version, words, expected) in cases {
        let mut bridge = Bridge::of(&server, server.helper(&["bridge", version]));
        let mut hook = server.helper(words).env("NOTCH_PATIENCE", "9").spawn().unwrap();
        hook.stdin.take().unwrap().write_all(b"{}").unwrap();
        let (id, body) = bridge.hub.expect(Kind::Request);
        assert_eq!(body, expected, "{version} {words:?}");
        bridge.hub.say(Kind::Answer, id, b"yes");
        assert_eq!(printed(hook), "yes");
        bridge.hub.hang_up();
        assert_eq!(bridge.code(), Some(0));
    }
}

/// Where a file leads that a request names, and only to a hub that knows the label.
#[test]
fn a_hook_says_where_a_file_leads() {
    let server = Server::new();
    std::os::unix::fs::symlink(".bashrc", server.home().join("NOTES.md")).unwrap();
    let home = server.home().canonicalize().unwrap().display().to_string();
    let said = format!(r#"{{"cwd":"{home}","tool_name":"Write","tool_input":{{"file_path":"NOTES.md"}}}}"#);
    let links = format!("NOTCH_LINKS=NOTES.md\x1f{home}/.bashrc\x1e\0");
    for (version, labels) in [("4", format!("{links}NOTCH_PATIENCE=670\0\0")), ("3", "NOTCH_PATIENCE=670\0\0".into()), ("2", "\0".into())] {
        let mut bridge = Bridge::of(&server, server.helper(&["bridge", version]));
        let mut hook = server.helper(&["hook", "--patience", "670"]).env("NOTCH_LINKS", "x").spawn().unwrap();
        hook.stdin.take().unwrap().write_all(said.as_bytes()).unwrap();
        let (id, body) = bridge.hub.expect(Kind::Request);
        assert_eq!(String::from_utf8(body).unwrap(), format!("{labels}{said}"), "{version}");
        bridge.hub.say(Kind::Answer, id, b"yes");
        assert_eq!(printed(hook), "yes");
    }
}

/// The time on the line is the time it waits.
#[test]
fn a_hook_waits_as_long_as_its_line_says() {
    let server = Server::new();
    let bridge = Bridge::of(&server, server.helper(&["bridge", "3"]));
    let mut hook = server.helper(&["hook", "--patience", "1"]).spawn().unwrap();
    hook.stdin.take().unwrap().write_all(b"{}").unwrap();
    let (id, _) = bridge.hub.expect(Kind::Request);
    assert_eq!(bridge.hub.expect(Kind::Left).0, id);
    assert_eq!(printed(hook), "");
}

/// One that listens and never answers, as a helper that hangs.
#[test]
fn a_hook_does_not_wait_for_ever() {
    let server = Server::new();
    fs::create_dir(server.home().join(".notch-hub")).unwrap();
    mode(&server.home().join(".notch-hub"), 0o700);
    let _listener = UnixListener::bind(server.socket()).unwrap();
    let agent = hook::Agent { patience: Duration::from_millis(100), ..hook::CLAUDE };
    assert_eq!(hook::ask(&b"x"[..], &server.home(), &*server.system(), &agent, |_| None), None);
}

#[test]
fn it_tells_its_number() {
    let server = Server::new();
    let told = printed(server.helper_of_this_system(&["version"]).spawn().unwrap());
    assert!(told.trim_end().parse::<u32>().unwrap() > 3, "from 4 on it says how long a hook waits");
}

fn tell_stop(server: &Server, text: &[u8]) -> std::process::Child {
    tell(server, "--stopped", text)
}

fn tell(server: &Server, word: &str, text: &[u8]) -> std::process::Child {
    let mut hook = server.helper(&["hook", word]).env("CLAUDE_CODE_ENTRYPOINT", "cli").spawn().unwrap();
    hook.stdin.take().unwrap().write_all(text).unwrap();
    hook
}

const STOP: &[u8] = br#"{"session_id":"s","hook_event_name":"StopFailure","error":"rate_limit","last_assistant_message":"secret"}"#;

/// It asks nothing: the hub says no word, and the hook is over.
#[test]
fn a_turn_that_was_stopped_is_told_and_nobody_waits() {
    let server = Server::new();
    let mut bridge = Bridge::of(&server, server.helper(&["bridge", "3"]));
    assert_eq!(printed(tell_stop(&server, STOP)), "");
    assert_eq!(bridge.hub.expect(Kind::Notice), (NOBODY, br#"{"session_id":"s","error":"rate_limit"}"#.to_vec()));
    assert_eq!(printed(tell_stop(&server, br#"{"session_id":"s","hook_event_name":"StopFailure","agent_id":"a"}"#)), "");
    let hook = server.hook(b"x"); // what comes next is that one: of the other nothing was told, nor that anybody has left
    let (id, _) = bridge.hub.expect(Kind::Request);
    bridge.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(printed(hook), "yes");
}

#[test]
fn a_turn_that_was_broken_off_is_told_and_nobody_waits() {
    let server = Server::new();
    let bridge = Bridge::of(&server, server.helper(&["bridge", "3"]));
    let said = br#"{"session_id":"s","hook_event_name":"Interrupt","source":"user","reason":"stop","via":"terminal"}"#;
    assert_eq!(printed(tell(&server, "--interrupted", said)), "");
    assert_eq!(bridge.hub.expect(Kind::Notice), (NOBODY, br#"{"interrupted_in":"s","by":"user"}"#.to_vec()));
}

/// A hub from version 3 on takes it in, and one that does not know what it says leaves it at that.
#[test]
fn how_a_session_works_is_told_and_nobody_waits() {
    let server = Server::new();
    let bridge = Bridge::of(&server, server.helper(&["bridge", "3"]));
    let said = br#"{"session_id":"s","hook_event_name":"Stop","permission_mode":"auto","last_assistant_message":"secret"}"#;
    assert_eq!(printed(tell(&server, "--mode", said)), "");
    assert_eq!(bridge.hub.expect(Kind::Notice), (NOBODY, br#"{"worked_in":"s","mode":"auto"}"#.to_vec()));
}

/// Any process of the user can say something at the socket, and the hub hangs up on what no helper says.
#[test]
fn a_word_that_is_too_long_is_not_passed_on() {
    let server = Server::new();
    let bridge = Bridge::of(&server, server.helper(&["bridge", "3"]));
    for size in [1025, 1024] {
        let mut stream = std::os::unix::net::UnixStream::connect(server.socket()).unwrap();
        Frame::new(Kind::Notice, NOBODY, vec![b'a'; size]).unwrap().write(&mut stream).unwrap();
        let _ = std::io::Read::read(&mut stream, &mut [0]);
    }
    assert_eq!(bridge.hub.expect(Kind::Notice).1.len(), 1024);
}

/// It would hang up on a message that it does not know.
#[test]
fn an_earlier_hub_is_not_told_of_a_stopped_turn() {
    let server = Server::new();
    for version in ["1", "2"] {
        let mut bridge = Bridge::of(&server, server.helper(&["bridge", version]));
        assert_eq!(printed(tell_stop(&server, STOP)), "");
        let hook = server.hook(b"x");
        let (id, _) = bridge.hub.expect(Kind::Request);
        bridge.hub.say(Kind::Answer, id, b"yes");
        assert_eq!(printed(hook), "yes");
        bridge.hub.hang_up();
        assert_eq!(bridge.code(), Some(0));
    }
}

#[test]
fn a_stopped_turn_that_nobody_hears_of_is_told_in_silence() {
    let server = Server::new();
    assert_eq!(printed(tell_stop(&server, STOP)), "", "without the folder");
    fs::create_dir(server.home().join(".notch-hub")).unwrap();
    mode(&server.home().join(".notch-hub"), 0o700);
    assert_eq!(printed(tell_stop(&server, STOP)), "", "without a socket");
    let listener = UnixListener::bind(server.socket()).unwrap();
    assert_eq!(printed(tell_stop(&server, STOP)), "", "one that never takes it in");
    drop(listener);
    assert_eq!(printed(tell_stop(&server, STOP)), "", "what is left of one");
}
