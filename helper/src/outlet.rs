//! The way out to the hub. Writing may take as long as the connection stands still, so it has a thread of its own.

use crate::frame::Frame;
use std::io::Write;
use std::sync::mpsc::{Receiver, SyncSender, channel, sync_channel};
use std::thread;
use std::time::Duration;

/// Room for a request of each hook at once and some more. Beyond that the hub does not listen.
const MOST: usize = 64;

pub struct Outlet {
    queue: SyncSender<Frame>,
    over: Receiver<()>,
}

impl Outlet {
    pub fn new(mut to: impl Write + Send + 'static) -> Outlet {
        let (queue, frames) = sync_channel::<Frame>(MOST);
        let (done, over) = channel();
        thread::spawn(move || {
            let _done = done; // gone with the thread
            for frame in frames {
                if frame.write(&mut to).is_err() {
                    return;
                }
            }
        });
        Outlet { queue, over }
    }

    /// Never waits. `false` when it cannot be said any more.
    pub fn say(&self, frame: Frame) -> bool {
        self.queue.try_send(frame).is_ok()
    }

    /// Gives what was said some time to go out.
    pub fn close(self, limit: Duration) {
        drop(self.queue);
        let _ = self.over.recv_timeout(limit);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::frame::{Kind, NOBODY};
    use std::io;
    use std::time::Instant;

    /// A connection that stands still.
    struct Stuck;

    impl Write for Stuck {
        fn write(&mut self, _: &[u8]) -> io::Result<usize> {
            loop {
                thread::park();
            }
        }
        fn flush(&mut self) -> io::Result<()> {
            Ok(())
        }
    }

    #[test]
    fn a_hub_that_does_not_listen_holds_up_nobody() {
        let outlet = Outlet::new(Stuck);
        let said = (0..1000).take_while(|_| outlet.say(Frame::bare(Kind::Alive, NOBODY))).count();
        assert!((MOST..=MOST + 1).contains(&said), "{said}"); // one may be on its way
        let start = Instant::now();
        outlet.close(Duration::from_millis(50));
        assert!(start.elapsed() < Duration::from_secs(30));
    }

    #[test]
    fn the_last_words_go_out() {
        let (mut from, to) = io::pipe().unwrap();
        let outlet = Outlet::new(to);
        assert!((0..50).all(|_| outlet.say(Frame::bare(Kind::Alive, NOBODY))));
        outlet.close(Duration::from_secs(30));
        assert_eq!((0..).map_while(|_| Frame::read(&mut from).unwrap()).count(), 50);
    }
}
