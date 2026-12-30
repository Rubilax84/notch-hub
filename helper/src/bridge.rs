//! Lives as long as the connection to the hub: brings it what hooks ask, and takes back to each its own answer.

use crate::asker::{self, News};
use crate::codex::Codex;
use crate::folder::{Door, Folder, Standing};
use crate::frame::{Frame, Id, Kind, NOBODY};
use crate::hook;
use crate::ids;
use crate::outlet::Outlet;
use crate::pace::Pace;
use crate::process::System;
use crate::sessions;
use crate::watch::Watch;
use std::collections::HashMap;
use std::io::{self, Read, Write};
use std::os::unix::ffi::OsStrExt;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::thread;
use std::time::Instant;

/// Which messages the hub knows. One of another version is not talked to.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Version {
    /// That of the hubs before Codex. They hang up on any kind of message that is new to them.
    First,
    /// With the sessions of Codex.
    Second,
    /// With how long a hook waits, and the turns that were stopped.
    Third,
    /// With where the files lead that a request names.
    Fourth,
}

impl Version {
    pub fn of(word: &str) -> Option<Version> {
        match word {
            "1" => Some(Version::First),
            "2" => Some(Version::Second),
            "3" => Some(Version::Third),
            "4" => Some(Version::Fourth),
            _ => None,
        }
    }
}

enum Event {
    Hub(Frame),
    HubOver,
    Hook(News),
    /// Something to be passed on to the hub.
    Say(Frame),
}

/// Runs until the hub is gone, says nothing for too long, or another helper has taken over. Then every hook that waits is let go.
pub fn run(
    input: impl Read + Send + 'static,
    output: impl Write + Send + 'static,
    home: &Path,
    system: Box<dyn System>,
    version: Version,
    pace: Pace,
) -> io::Result<()> {
    let folder = Folder::make(home, &*system)?;
    let door = Door::open(&folder, &ids::file_name()?)?;
    let outlet = Outlet::new(output);
    let (events, news) = channel();
    let hello = Frame::new(Kind::Hello, NOBODY, home.as_os_str().as_bytes().to_vec()).ok_or(io::ErrorKind::InvalidInput)?;
    outlet.say(hello);
    hear_the_hub(input, events.clone());
    hear_the_hooks(&door, pace, events.clone())?;
    let watch = watch(home.to_owned(), system.into(), version, pace, &events);

    let mut bridge = Bridge { outlet, events, open: HashMap::new(), watch, version, pace };
    let end = bridge.work(&news, &door);
    bridge.open.values().for_each(asker::hang_up);
    drop(door);
    if end == End::TakenOver {
        bridge.outlet.say(Frame::bare(Kind::TakenOver, NOBODY));
    }
    bridge.outlet.close(pace.farewell);
    Ok(())
}

#[derive(PartialEq, Eq)]
enum End {
    Over,
    TakenOver,
}

struct Bridge {
    outlet: Outlet,
    events: Sender<Event>,
    /// Who waits for an answer. Whoever gets one is taken out first, so nobody can get two.
    open: HashMap<Id, UnixStream>,
    watch: Watch,
    version: Version,
    pace: Pace,
}

impl Bridge {
    fn work(&mut self, news: &Receiver<Event>, door: &Door) -> End {
        let start = Instant::now();
        let (mut silent_at, mut sign_at, mut look_at) = (start + self.pace.silence, start + self.pace.sign, start + self.pace.look);
        loop {
            let now = Instant::now();
            if now >= silent_at {
                return End::Over;
            }
            if now >= look_at {
                look_at = now + self.pace.look;
                match door.standing() {
                    Standing::Mine => {}
                    Standing::Taken => return End::TakenOver,
                    Standing::Missing => return End::Over,
                }
            }
            if now >= sign_at {
                sign_at = now + self.pace.sign;
                if !self.outlet.say(Frame::bare(Kind::Alive, NOBODY)) {
                    return End::Over;
                }
            }
            match news.recv_timeout(silent_at.min(sign_at).min(look_at) - now) {
                Ok(event) => {
                    if matches!(event, Event::Hub(_)) {
                        silent_at = Instant::now() + self.pace.silence;
                    }
                    if !self.take(event) {
                        return End::Over;
                    }
                    self.watch.look_often(!self.open.is_empty());
                }
                Err(RecvTimeoutError::Timeout) => {}
                Err(RecvTimeoutError::Disconnected) => return End::Over,
            }
        }
    }

    /// `false` when it is over.
    fn take(&mut self, event: Event) -> bool {
        match event {
            Event::HubOver => false,
            Event::Say(frame) => self.outlet.say(frame),
            Event::Hook(News::Asked(id, way_back, request)) => {
                self.open.insert(id, way_back);
                let request = match self.version {
                    Version::First | Version::Second => hook::without_patience(request),
                    Version::Third => hook::without_links(request),
                    Version::Fourth => request,
                };
                Frame::new(Kind::Request, id, request).is_some_and(|frame| self.outlet.say(frame))
            }
            Event::Hook(News::Left(id)) => match self.open.remove(&id) {
                Some(_) => self.outlet.say(Frame::bare(Kind::Left, id)),
                None => true, // answered or let go: it was we who hung up
            },
            // An earlier hub hangs up on a message it does not know.
            Event::Hook(News::Stopped(_)) if self.version < Version::Third => true,
            Event::Hook(News::Stopped(word)) => Frame::new(Kind::Stopped, NOBODY, word).is_some_and(|frame| self.outlet.say(frame)),
            Event::Hub(Frame { kind: Kind::Alive, .. }) => true,
            Event::Hub(Frame { kind: Kind::LetGo, id, .. }) => {
                self.open.remove(&id).iter().for_each(asker::hang_up);
                true
            }
            Event::Hub(Frame { kind: Kind::Answer, id, payload }) => self.answer(id, payload),
            Event::Hub(_) => false,
        }
    }

    fn answer(&mut self, id: Id, answer: Vec<u8>) -> bool {
        let Some(way_back) = self.open.remove(&id) else {
            return self.outlet.say(Frame::bare(Kind::NotOpen, id));
        };
        let (events, limit) = (self.events.clone(), self.pace.answer);
        thread::spawn(move || {
            if let Some(kind) = asker::answer(way_back, answer, limit) {
                let _ = events.send(Event::Say(Frame::bare(kind, id)));
            }
        });
        true
    }
}

fn hear_the_hub(mut input: impl Read + Send + 'static, events: Sender<Event>) {
    thread::spawn(move || {
        while let Ok(Some(frame)) = Frame::read(&mut input) {
            if events.send(Event::Hub(frame)).is_err() {
                return;
            }
        }
        let _ = events.send(Event::HubOver);
    });
}

fn hear_the_hooks(door: &Door, pace: Pace, events: Sender<Event>) -> io::Result<()> {
    let listener = door.listener.try_clone()?;
    thread::spawn(move || asker::welcome(&listener, pace, move |news| events.send(Event::Hook(news)).is_ok()));
    Ok(())
}

/// Each agent's sessions on a thread of their own: a long file of one holds up nothing of the other. What is given back is that of Claude,
/// whose sessions tell what becomes of a request.
fn watch(home: PathBuf, system: Arc<dyn System>, version: Version, pace: Pace, events: &Sender<Event>) -> Watch {
    let tell = |events: Sender<Event>| move |list| events.send(Event::Say(list)).is_ok();
    if version >= Version::Second {
        let (system, mut codex) = (system.clone(), Codex::default());
        Watch::start(Kind::HeldSessions, pace, move || codex.list(&*system), tell(events.clone()));
    }
    Watch::start(Kind::Sessions, pace, move || sessions::list(&home, &*system), tell(events.clone()))
}
