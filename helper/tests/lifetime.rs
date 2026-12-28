//! When a helper ends, and what it tells of the sessions. Where time matters it runs in here, at another pace.

mod common;

use common::{Bridge, Hub, LONG, Server, asker};
use notch_remote::bridge;
use notch_remote::frame::{Kind, NOBODY};
use notch_remote::pace::Pace;
use std::fs;
use std::io::Read;
use std::os::unix::net::UnixStream;
use std::sync::mpsc::{Receiver, channel};
use std::thread;
use std::time::{Duration, Instant};

fn here(server: &Server, pace: Pace) -> (Hub<UnixStream>, Receiver<bool>) {
    let (ours, theirs) = UnixStream::pair().unwrap();
    let hub = Hub::new(ours.try_clone().unwrap(), ours);
    let (home, processes, (tell, told)) = (server.home(), server.processes(), channel());
    thread::spawn(move || {
        let input = theirs.try_clone().unwrap();
        let is_well = bridge::run(input, theirs.try_clone().unwrap(), &home, processes, pace).is_ok();
        let _ = theirs.shutdown(std::net::Shutdown::Both);
        let _ = tell.send(is_well);
    });
    hub.expect(Kind::Hello);
    (hub, told)
}

#[test]
fn a_hub_that_says_nothing_is_dead() {
    let server = Server::new();
    let silence = Duration::from_secs(3);
    let (mut hub, over) = here(&server, Pace { silence, ..Pace::default() });
    let mut waiting = asker(&server);
    hub.expect(Kind::Request);
    let start = Instant::now();
    while start.elapsed() < silence + silence / 2 {
        hub.say(Kind::Alive, NOBODY, b"");
        assert!(over.recv_timeout(Duration::from_millis(50)).is_err(), "it was spoken to");
    }
    let last = Instant::now();
    assert!(over.recv_timeout(LONG).unwrap());
    assert!(last.elapsed() > silence / 2);
    assert_eq!(waiting.read(&mut [0]).unwrap(), 0);
    assert!(!server.socket().exists());
}

#[test]
fn it_gives_signs_of_life_and_only_counts_words_of_the_hub() {
    let server = Server::new();
    let (ours, theirs) = UnixStream::pair().unwrap();
    let pace = Pace { silence: Duration::from_secs(2), sign: Duration::from_millis(100), ..Pace::default() };
    let (home, processes, output) = (server.home(), server.processes(), theirs.try_clone().unwrap());
    let run = thread::spawn(move || bridge::run(theirs, output, &home, processes, pace).is_ok());
    // It hears nothing, and what it says itself, or a hook does, is no word of the hub.
    let signs = (0..).map_while(|_| notch_remote::frame::Frame::read(&mut &ours).unwrap_or(None)).take_while(|_| !run.is_finished());
    assert!(signs.filter(|frame| frame.kind == Kind::Alive).take(5).count() == 5);
    assert!(run.join().unwrap());
}

/// The later one gets all that is asked from then on. The earlier one must not take the socket away with it.
#[test]
fn a_helper_gives_way_to_the_next() {
    let server = Server::new();
    let mut first = Bridge::start(&server);
    let hook = server.hook(b"x");
    first.hub.expect(Kind::Request);
    let mut second = Bridge::start(&server);
    first.hub.expect(Kind::TakenOver);
    assert_eq!(first.hub.next(), None);
    assert_eq!(first.code(), Some(0));
    assert_eq!(common::printed(hook), "");

    let hook = server.hook(b"y");
    let (id, _) = second.hub.expect(Kind::Request);
    second.hub.say(Kind::Answer, id, b"yes");
    assert_eq!(common::printed(hook), "yes");
}

/// Then nobody has taken it over, and the hub may come again.
#[test]
fn without_its_socket_it_ends_and_blames_nobody() {
    let server = Server::new();
    let mut bridge = Bridge::start(&server);
    fs::remove_file(server.socket()).unwrap();
    assert_eq!(bridge.hub.next(), None);
    assert_eq!(bridge.code(), Some(0));
}

/// An answer that is larger than what a deaf hook has room for: nobody knows what became of it, so nothing is said of it.
#[test]
fn a_deaf_hook_holds_up_nobody() {
    let server = Server::new();
    let (mut hub, _over) = here(&server, Pace { answer: Duration::from_millis(300), ..Pace::default() });
    let mut deaf = asker(&server);
    let (lost, _) = hub.expect(Kind::Request);
    hub.say(Kind::Answer, lost, &vec![b'a'; 1_000_000]);
    let hook = server.hook(b"x");
    let (id, _) = hub.expect(Kind::Request);
    hub.say(Kind::Answer, id, b"yes");
    assert_eq!(hub.expect(Kind::Delivered).0, id);
    assert_eq!(common::printed(hook), "yes");
    // It was hung up on, in the middle of the answer.
    let mut got = Vec::new();
    thread::sleep(Duration::from_millis(600));
    deaf.read_to_end(&mut got).unwrap();
    assert!(!got.is_empty() && got.len() < 1_000_000);
    hub.say(Kind::Answer, lost, b"yes");
    assert_eq!(hub.expect(Kind::NotOpen).0, lost, "the first word of it");
}

fn entry(id: u32, is_printing: bool, start: u64, text: &str) -> Vec<u8> {
    let length = (text.len() as u32).to_be_bytes();
    [&id.to_be_bytes()[..], &[is_printing as u8], &start.to_be_bytes(), &length, text.as_bytes()].concat()
}

#[test]
fn tells_the_sessions_when_they_change() {
    let server = Server::new();
    server.write("notes", "");
    let bridge = Bridge::start(&server);
    assert_eq!(bridge.hub.next_list(), b"", "none is an answer too");

    server.starts(7, 5000, &["claude"]);
    server.write(".claude/sessions/7.json", "{}");
    assert_eq!(bridge.hub.next_list(), entry(7, false, 5000, "{}"));

    server.starts(12, 6000, &["claude", "a question", "-p"]);
    server.write(".claude-work/sessions/12.json", "{12}");
    assert_eq!(bridge.hub.next_list(), [entry(7, false, 5000, "{}"), entry(12, true, 6000, "{12}")].concat());

    server.write(".claude/sessions/7.json", "{7}");
    assert_eq!(bridge.hub.next_list(), [entry(7, false, 5000, "{7}"), entry(12, true, 6000, "{12}")].concat());

    server.ends(7); // its file stays
    assert_eq!(bridge.hub.next_list(), entry(12, true, 6000, "{12}"));

    server.starts(12, 7000, &["claude", "--print"]); // the id again, another process
    assert_eq!(bridge.hub.next_list(), entry(12, true, 7000, "{12}"));
}

/// The same again is no news: the list after the first is that of the next change.
#[test]
fn says_nothing_while_nothing_changes() {
    let server = Server::new();
    let (hub, _over) = here(&server, Pace { sessions: Duration::from_millis(20), ..Pace::default() });
    assert_eq!(hub.next_list(), b"");
    thread::sleep(Duration::from_millis(300));
    server.starts(7, 1, &[]);
    server.write(".claude/sessions/7.json", "{}");
    assert_eq!(hub.next_list(), entry(7, false, 1, "{}"));
}
