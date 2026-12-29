//! Looks at the sessions of one agent again and again, and tells what has changed.

use crate::frame::{Frame, Kind, NOBODY};
use crate::pace::Pace;
use std::io;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread::{self, Thread};
use std::time::SystemTime;

pub struct Watch {
    is_often: Arc<AtomicBool>,
    thread: Thread,
}

impl Watch {
    /// Gives `tell` the whole of what `look` finds, as a message of this kind, but only when it has changed, for as long as it says that it is heard.
    pub fn start(
        kind: Kind,
        pace: Pace,
        mut look: impl FnMut() -> io::Result<Vec<u8>> + Send + 'static,
        tell: impl Fn(Frame) -> bool + Send + 'static,
    ) -> Watch {
        let is_often = Arc::new(AtomicBool::new(false));
        let often = is_often.clone();
        let running = thread::spawn(move || {
            let mut told = None;
            loop {
                if let Ok(list) = look()
                    && told.as_ref() != Some(&list)
                {
                    let news = told_at(SystemTime::now(), &list);
                    told = Some(list);
                    if !Frame::new(kind, NOBODY, news).is_some_and(&tell) {
                        return;
                    }
                }
                thread::park_timeout(if often.load(Ordering::SeqCst) { pace.sessions_while_asked } else { pace.sessions });
            }
        });
        Watch { is_often, thread: running.thread().clone() }
    }

    /// While somebody waits for an answer. Claude does not end a hook when the user says yes in the terminal: only the session tells of it,
    /// and one that waits for a moment only would not be seen waiting at all.
    pub fn look_often(&self, is_often: bool) {
        if self.is_often.swap(is_often, Ordering::SeqCst) != is_often && is_often {
            self.thread.unpark();
        }
    }
}

/// The list with the time of this computer, in milliseconds since 1970: that of the Mac may be another.
fn told_at(time: SystemTime, list: &[u8]) -> Vec<u8> {
    let time = time.duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default().as_millis() as u64;
    [&time.to_be_bytes()[..], list].concat()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{Duration, UNIX_EPOCH};

    /// The same bytes stand in the tests of the hub.
    #[test]
    fn the_time_stands_before_the_list() {
        let time = UNIX_EPOCH + Duration::from_millis(0x0102_0304_0506);
        assert_eq!(told_at(time, b"ab"), b"\0\0\x01\x02\x03\x04\x05\x06ab");
        assert_eq!(told_at(UNIX_EPOCH - Duration::from_secs(1), b""), [0; 8], "a clock that was never set");
    }
}
