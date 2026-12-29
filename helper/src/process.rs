//! What the system tells of processes. Each kind of system has a file of its own.

#[cfg(target_os = "macos")]
mod mac;
mod proc_folder;

pub use proc_folder::ProcFolder;
use std::io;

pub trait Processes: Send {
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

/// Those of the system this was built for.
pub fn here() -> Box<dyn Processes> {
    #[cfg(target_os = "macos")]
    return Box::new(mac::Mac);
    #[cfg(not(target_os = "macos"))]
    return Box::new(ProcFolder::new("/proc".into()));
}

/// The arguments go no further: a question to Claude may be in them.
fn is_printing<'a>(mut words: impl Iterator<Item = &'a [u8]>) -> bool {
    words.any(|word| word == b"-p" || word == b"--print")
}
