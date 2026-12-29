//! Looks at the sessions again and again, and tells what has changed.

use crate::frame::{Frame, Kind, NOBODY};
use crate::pace::Pace;
use crate::process::Processes;
use crate::sessions;
use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread::{self, Thread};
use std::time::SystemTime;

pub struct Watch {
    is_often: Arc<AtomicBool>,
    thread: Thread,
}

impl Watch {
    /// Gives `tell` the whole list, but only when it has changed, for as long as it says that it is heard.
    pub fn start(home: &Path, processes: Box<dyn Processes>, pace: Pace, tell: impl Fn(Frame) -> bool + Send + 'static) -> Watch {
        let (home, is_often) = (home.to_owned(), Arc::new(AtomicBool::new(false)));
        let often = is_often.clone();
        let running = thread::spawn(move || {
            let mut told = None;
            loop {
                if let Ok(list) = sessions::list(&home, &*processes)
                    && told.as_ref() != Some(&list)
                {
                    let news = sessions::told_at(SystemTime::now(), &list);
                    told = Some(list);
                    if !Frame::new(Kind::Sessions, NOBODY, news).is_some_and(&tell) {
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
