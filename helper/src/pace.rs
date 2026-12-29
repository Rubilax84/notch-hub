//! How long things may take.

use std::time::Duration;

#[derive(Clone, Copy)]
pub struct Pace {
    /// Without a word from the hub for this long the connection counts as dead.
    pub silence: Duration,
    /// Between two signs of life.
    pub sign: Duration,
    /// Between two looks at whether the socket is still ours.
    pub look: Duration,
    /// Between two looks at the sessions.
    pub sessions: Duration,
    /// The same while a hook waits for its answer.
    pub sessions_while_asked: Duration,
    /// For a hook to say what it wants.
    pub request: Duration,
    /// For a hook to take its answer.
    pub answer: Duration,
    /// For the last words to go out.
    pub farewell: Duration,
}

impl Default for Pace {
    fn default() -> Pace {
        let seconds = Duration::from_secs;
        Pace {
            silence: seconds(20),
            sign: seconds(5),
            look: seconds(1),
            sessions: seconds(2),
            sessions_while_asked: Duration::from_millis(250),
            request: seconds(5),
            answer: seconds(2),
            farewell: seconds(2),
        }
    }
}
