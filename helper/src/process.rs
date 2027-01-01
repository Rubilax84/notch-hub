//! What the system tells of processes. Each kind of system has a file of its own.

#[cfg(target_os = "macos")]
mod mac;
mod proc_folder;

pub use proc_folder::ProcFolder;
use std::io;
use std::path::PathBuf;

/// All that is asked of a system.
pub trait System: Processes + Programs + Send + Sync {}
impl<Any: Processes + Programs + Send + Sync> System for Any {}

pub trait Processes {
    /// Who runs this program.
    fn user(&self) -> io::Result<u32>;
    /// `None` when it has ended.
    fn find(&self, id: u32) -> Option<Process>;
}

/// A process that runs.
#[derive(Debug, PartialEq, Eq)]
pub struct Process {
    /// As Claude there writes it: on Linux in ticks since the computer was started, on a Mac in seconds since 1970.
    /// With the id it tells one process from all others.
    pub start: u64,
    /// It was started to print one answer and end.
    pub is_printing: bool,
}

pub trait Programs {
    /// Those of this user that have this name, by their ids.
    fn running(&self, name: &str) -> io::Result<Vec<Program>>;
    /// The files a process holds open, by their paths. An error also where the system does not let this user see them.
    fn open_files(&self, id: u32) -> io::Result<Vec<PathBuf>>;
}

/// A process that runs, as far as it matters for whose session is alive.
#[derive(Debug, PartialEq, Eq)]
pub struct Program {
    pub id: u32,
    /// It was started in a terminal, or in something that acts as one.
    pub has_terminal: bool,
    /// Whoever started it is gone or never was there: it serves in the background on its own.
    pub is_on_its_own: bool,
    /// In milliseconds since 1970. `None` when the system does not tell.
    pub started: Option<u64>,
    /// When the latest of the commands began that it has started and that still run, as `started`. A command leads a group of processes of its own,
    /// so that all of it can be ended at once; a helper that a program starts for itself stays in the group of that.
    pub command: Option<u64>,
}

/// Our own hook is started as a command is, and asks for leave before one.
const OURS: &[u8] = b"notch-remote";

/// Whether somebody has started this process as a command.
fn is_command(id: u32, group: u32, name: &[u8]) -> bool {
    group == id && name != OURS
}

/// The system this was built for.
pub fn here() -> Box<dyn System> {
    #[cfg(target_os = "macos")]
    return Box::new(mac::Mac);
    #[cfg(not(target_os = "macos"))]
    return Box::new(ProcFolder::new("/proc".into()));
}

/// The arguments go no further: a question to Claude may be in them.
fn is_printing<'a>(mut words: impl Iterator<Item = &'a [u8]>) -> bool {
    words.any(|word| word == b"-p" || word == b"--print")
}
