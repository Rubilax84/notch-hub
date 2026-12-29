//! Which files the helper takes for sessions, and which it leaves alone.

mod common;

use common::{Bridge, Server, mode};
use notch_remote::frame::ROOM;
use notch_remote::sessions;
use std::fs;
use std::os::unix::fs::symlink;
use std::time::{Duration, UNIX_EPOCH};

/// The ids in a list, with what stands in their files.
fn told(server: &Server) -> Vec<(u32, Vec<u8>)> {
    let list = sessions::list(&server.home(), &*server.processes()).unwrap();
    let mut rest = &list[..];
    let mut found = Vec::new();
    while !rest.is_empty() {
        let number = |at: usize| u32::from_be_bytes(rest[at..at + 4].try_into().unwrap());
        let (id, length) = (number(0), number(13) as usize);
        found.push((id, rest[17..17 + length].to_vec()));
        rest = &rest[17 + length..];
    }
    found
}

fn ids(server: &Server) -> Vec<u32> {
    told(server).into_iter().map(|(id, _)| id).collect()
}

fn alive(server: &Server, ids: impl IntoIterator<Item = u32>) {
    ids.into_iter().for_each(|id| server.starts(id, 1, &["claude"]));
}

#[test]
fn only_files_named_after_a_process_that_runs() {
    let server = Server::new();
    alive(&server, [7, 8]);
    for name in ["7.json", "7.abc.key", "+8.json", "8.txt", "8", "-8.json", "notes.json", ".json", "9.json", "99999999999.json"] {
        server.write(&format!(".claude/sessions/{name}"), name);
    }
    assert_eq!(told(&server), [(7, b"7.json".to_vec())]);
}

#[test]
fn in_every_config_folder_and_in_no_other() {
    let server = Server::new();
    alive(&server, 1..=6);
    for (id, folder) in [(1, ".claude"), (2, ".claude-work"), (3, ".claudette"), (4, "claude"), (5, "x/.claude")] {
        server.write(&format!("{folder}/sessions/{id}.json"), "{}");
    }
    server.write(".claude-file", ""); // no folder
    fs::create_dir(server.home().join(".claude-empty")).unwrap();
    server.write(".claude-odd/sessions", "a file");
    symlink(server.home().join(".claude"), server.home().join(".claude-link")).unwrap();
    assert_eq!(ids(&server), [1, 2], "and a folder with two names is one");
}

#[test]
fn what_cannot_be_entered_is_left_out_and_the_rest_told() {
    let server = Server::new();
    alive(&server, [1, 2, 3]);
    server.write(".claude/sessions/1.json", "{}");
    server.write(".claude/sessions/3.json", "{}");
    server.write(".claude-other/sessions/2.json", "{}");
    mode(&server.home().join(".claude-other/sessions"), 0);
    mode(&server.home().join(".claude/sessions/3.json"), 0);
    assert_eq!(ids(&server), [1]);
    mode(&server.home().join(".claude-other/sessions"), 0o700);
}

/// Opening a pipe would wait for ever.
#[test]
fn only_plain_files_are_opened() {
    let server = Server::new();
    alive(&server, [1, 2, 3, 4]);
    server.write(".claude/sessions/1.json", "{}");
    let folder = server.home().join(".claude/sessions");
    assert!(std::process::Command::new("mkfifo").arg(folder.join("2.json")).status().unwrap().success());
    fs::create_dir(folder.join("3.json")).unwrap();
    symlink("nowhere", folder.join("4.json")).unwrap();
    assert_eq!(ids(&server), [1]);
}

#[test]
fn a_file_has_its_limit_and_the_list_has_one() {
    let server = Server::new();
    alive(&server, 1..=5);
    server.write(".claude/sessions/1.json", vec![b'a'; 1_048_577]);
    server.write(".claude/sessions/2.json", vec![b'b'; 1_048_576]);
    server.write(".claude/sessions/3.json", vec![b'c'; 100_000]); // no room beside the one before
    server.write(".claude/sessions/4.json", vec![b'd'; ROOM - 8 - 1_048_576 - 17 - 17 - 16]);
    server.write(".claude/sessions/5.json", "");
    assert_eq!(ids(&server), [2, 4], "an empty one takes 17, and 16 are left beside the time");
}

#[test]
fn two_hundred_that_live_however_many_are_left_behind() {
    let server = Server::new();
    alive(&server, 301..=505);
    for id in 1..=505 {
        server.write(&format!(".claude/sessions/{id}.json"), "{}");
    }
    assert_eq!(ids(&server), (301..=500).collect::<Vec<_>>());
}

/// The same bytes stand in the tests of the hub.
#[test]
fn the_time_stands_before_the_list() {
    let time = UNIX_EPOCH + Duration::from_millis(0x0102_0304_0506);
    assert_eq!(sessions::told_at(time, b"ab"), b"\0\0\x01\x02\x03\x04\x05\x06ab");
    assert_eq!(sessions::told_at(UNIX_EPOCH - Duration::from_secs(1), b""), [0; 8], "a clock that was never set");
}

/// As it is started on a server: nothing stands for the processes there.
#[test]
fn asks_the_system_it_runs_on() {
    let server = Server::new();
    let mut ended = std::process::Command::new("true").spawn().unwrap();
    ended.wait().unwrap();
    for id in [std::process::id(), ended.id()] {
        server.write(&format!(".claude/sessions/{id}.json"), "{}");
    }
    let bridge = Bridge::of(&server, server.helper_of_this_system(&["bridge", "1"]));
    let list = bridge.hub.next_list();
    assert_eq!((&list[..4], list.len()), (&std::process::id().to_be_bytes()[..], 17 + 2), "this one runs, the other does not");
    assert!(list[5..13].iter().any(|byte| *byte != 0));
}

/// A list that is empty because nothing could be read would say that all are over.
#[test]
fn not_knowing_is_no_list() {
    let server = Server::new();
    fs::remove_dir_all(server.home()).unwrap();
    assert!(sessions::list(&server.home(), &*server.processes()).is_err());
}
