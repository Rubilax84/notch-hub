//! The hooks that come to the socket, each on a thread of its own, so that a slow one holds up nobody.

use crate::frame::{Frame, Id, Kind};
use crate::ids;
use crate::pace::Pace;
use std::io::{self, Read, Write};
use std::net::Shutdown;
use std::os::unix::net::{UnixListener, UnixStream};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

/// Room for an id and a word, many times over. The hub takes no longer one, and `stop.rs` makes none.
pub const LONGEST_STOP: usize = 1024;
/// More than this at once are turned away: then Claude asks by itself.
pub const MOST: usize = 32;

pub enum News {
    /// Somebody asks and waits by this stream.
    Asked(Id, UnixStream, Vec<u8>),
    Left(Id),
    /// Somebody has told that a turn was stopped, and is gone.
    Stopped(Vec<u8>),
}

/// Takes in whoever comes, for as long as `tell` says that it is heard.
pub fn welcome(listener: &UnixListener, pace: Pace, tell: impl Fn(News) -> bool + Clone + Send + 'static) {
    let seats = Arc::new(());
    loop {
        let Ok((stream, _)) = listener.accept() else {
            // No file handles left, say. Whoever is at the door stays there.
            thread::sleep(pace.look);
            continue;
        };
        if Arc::strong_count(&seats) > MOST {
            continue;
        }
        let (seat, tell) = (seats.clone(), tell.clone());
        // Where no thread can be had the stream is closed, and the hook ends in silence.
        let _ = thread::Builder::new().spawn(move || {
            let _seat = seat;
            attend(stream, pace, tell)
        });
    }
}

fn attend(mut stream: UnixStream, pace: Pace, tell: impl Fn(News) -> bool) {
    let mut timed = Timed { stream: &stream, until: Instant::now() + pace.request };
    let Ok(Some(request)) = Frame::read(&mut timed) else { return };
    if request.kind == Kind::Stopped {
        // Anybody of this user can say something here, and the hub is not to be told all of it.
        if request.payload.len() <= LONGEST_STOP {
            tell(News::Stopped(request.payload));
        }
        return;
    }
    let (Ok(id), Ok(way_back)) = (ids::fresh(), stream.try_clone()) else { return };
    if request.kind != Kind::Request || stream.set_read_timeout(None).is_err() || !tell(News::Asked(id, way_back, request.payload)) {
        return;
    }
    // One that waits has nothing more to say. Whatever comes now, it is over.
    let _ = stream.read(&mut [0]);
    tell(News::Left(id));
}

/// Writes the answer and hangs up. What the hub is to be told of it, `None` when a part of it went out and nobody knows more.
pub fn answer(mut stream: UnixStream, answer: Vec<u8>, limit: Duration) -> Option<Kind> {
    let frame = Frame::new(Kind::Answer, crate::frame::NOBODY, answer)?.bytes();
    let mut written = 0;
    if stream.set_write_timeout(Some(limit)).is_ok() {
        while written < frame.len() {
            match stream.write(&frame[written..]) {
                Ok(count) if count > 0 => written += count,
                Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
                _ => break,
            }
        }
    }
    hang_up(&stream);
    match written {
        0 => Some(Kind::NotOpen),
        all if all == frame.len() => Some(Kind::Delivered),
        _ => None,
    }
}

/// Also for the thread that still listens to it.
pub fn hang_up(stream: &UnixStream) {
    let _ = stream.shutdown(Shutdown::Both);
}

/// Reads until a moment, however slowly the bytes come.
struct Timed<'a> {
    stream: &'a UnixStream,
    until: Instant,
}

impl Read for Timed<'_> {
    fn read(&mut self, into: &mut [u8]) -> io::Result<usize> {
        let left = self.until.saturating_duration_since(Instant::now());
        if left.is_zero() {
            return Err(io::ErrorKind::TimedOut.into());
        }
        self.stream.set_read_timeout(Some(left))?;
        self.stream.read(into)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const LIMIT: Duration = Duration::from_millis(200);

    #[test]
    fn tells_what_became_of_an_answer() {
        let (ours, mut theirs) = UnixStream::pair().unwrap();
        assert_eq!(answer(ours, b"yes".to_vec(), LIMIT), Some(Kind::Delivered));
        assert_eq!(Frame::read(&mut theirs).unwrap().unwrap().payload, b"yes");
        assert_eq!(theirs.read(&mut [0]).unwrap(), 0, "and hung up");

        // One that has just been ended, of which nobody has heard yet.
        let (ours, theirs) = UnixStream::pair().unwrap();
        drop(theirs);
        assert_eq!(answer(ours, b"yes".to_vec(), LIMIT), Some(Kind::NotOpen));

        let (ours, _deaf) = UnixStream::pair().unwrap();
        assert_eq!(answer(ours, vec![0; 1_000_000], LIMIT), None);
    }
}
