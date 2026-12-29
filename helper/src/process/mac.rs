//! macOS is asked by calls of its own. These are the only ones in the helper that Rust cannot check.
#![allow(unsafe_code)]

use super::{Process, Processes, is_printing};
use std::ffi::{c_int, c_uint, c_void};
use std::io;
use std::ptr;

pub struct Mac;

impl Processes for Mac {
    fn user(&self) -> io::Result<u32> {
        Ok(geteuid())
    }

    fn find(&self, id: u32) -> Option<Process> {
        let id = c_int::try_from(id).ok()?;
        let start = start(id)?;
        // One that ends just now has no arguments any more; the next list is without it.
        let all = arguments(id).unwrap_or_default();
        Some(Process { start, is_printing: is_printing(words(&all)) })
    }
}

unsafe extern "C" {
    safe fn geteuid() -> c_uint;
    fn proc_pidinfo(id: c_int, question: c_int, argument: u64, answer: *mut c_void, size: c_int) -> c_int;
    fn sysctl(name: *mut c_int, words: c_uint, answer: *mut c_void, size: *mut usize, new: *mut c_void, new_size: usize) -> c_int;
}

/// In whole seconds since 1970. `None` when it has ended, also when nobody has taken notice of that yet, and for those of other users.
fn start(id: c_int) -> Option<u64> {
    /// `PROC_PIDTBSDINFO`, which is answered with a `struct proc_bsdinfo`.
    const FACTS: c_int = 3;
    /// Where `pbi_start_tvsec` stands in it.
    const START: usize = 120 / size_of::<u64>();
    let mut facts = [0u64; 136 / size_of::<u64>()];
    let size = size_of_val(&facts) as c_int;
    // SAFETY: at most `size` bytes are written, and `facts` has as many; any bytes are good numbers.
    let filled = unsafe { proc_pidinfo(id, FACTS, 0, facts.as_mut_ptr().cast(), size) };
    (filled == size).then_some(facts[START])
}

/// What `KERN_PROCARGS2` gives: how many arguments there are, the path of the program, zeros, then each argument with a zero behind it,
/// and then the environment.
fn arguments(id: c_int) -> Option<Vec<u8>> {
    /// `ARG_MAX`: no process has more.
    const MOST: usize = 1 << 20;
    let mut name = [1, 49, id]; // CTL_KERN, KERN_PROCARGS2
    let mut all = vec![0u8; MOST];
    let mut size = all.len();
    // SAFETY: `name` has as many words as is said, at most `size` bytes are written, and `all` has as many; nothing is set.
    let result = unsafe { sysctl(name.as_mut_ptr(), name.len() as c_uint, all.as_mut_ptr().cast(), &mut size, ptr::null_mut(), 0) };
    all.truncate(size);
    (result == 0).then_some(all)
}

/// Only the arguments: nothing of the environment.
fn words(all: &[u8]) -> impl Iterator<Item = &[u8]> {
    let (count, rest) = all.split_first_chunk().map_or((0, all), |(count, rest)| (i32::from_ne_bytes(*count), rest));
    let path_end = rest.iter().position(|byte| *byte == 0).unwrap_or(rest.len());
    let rest = &rest[path_end..];
    let first = rest.iter().position(|byte| *byte != 0).unwrap_or(rest.len());
    rest[first..].split(|byte| *byte == 0).take(usize::try_from(count).unwrap_or(0))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::{Command, Stdio};
    use std::time::{Duration, SystemTime, UNIX_EPOCH};

    fn told(count: i32, rest: &str) -> Vec<Vec<u8>> {
        words(&[&count.to_ne_bytes()[..], rest.as_bytes()].concat()).map(<[u8]>::to_vec).collect()
    }

    #[test]
    fn reads_the_arguments_and_nothing_behind_them() {
        assert_eq!(told(2, "/bin/x\0\0\0x\0-p\0A=--print\0"), [&b"x"[..], b"-p"]);
        assert_eq!(told(3, "/bin/x\0x\0\0b\0A=1\0"), [&b"x"[..], b"", b"b"], "an empty one is one");
        for count in [0, -1, i32::MIN] {
            assert!(told(count, "/bin/x\0x\0").is_empty());
        }
        assert_eq!(told(i32::MAX, "/bin/x\0x"), [b"x"]);
        for all in [&b""[..], b"\x01\0", b"\x01\0\0\0"] {
            assert!(words(all).all(<[u8]>::is_empty));
        }
    }

    #[test]
    fn finds_a_process_until_it_has_ended() {
        let now = || SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_secs();
        let before = now();
        let sleep =
            |words: &[&str]| Command::new("/bin/sh").args(["-c", "read x", "sh"]).args(words).stdin(Stdio::piped()).spawn().unwrap();
        for (words, is_printing) in [(&["--print"][..], true), (&["-p"], true), (&["print", "-pp"], false)] {
            let mut child = sleep(words);
            // For a moment it is still a copy of this program.
            let until = SystemTime::now() + Duration::from_secs(20);
            while Mac.find(child.id()).unwrap().is_printing != is_printing && SystemTime::now() < until {
                std::thread::sleep(Duration::from_millis(5));
            }
            let found = Mac.find(child.id()).unwrap();
            assert_eq!(found.is_printing, is_printing, "{words:?}");
            assert!((before..=now()).contains(&found.start), "{found:?}");
            child.kill().unwrap();
            let until = SystemTime::now() + Duration::from_secs(20);
            while Mac.find(child.id()).is_some() {
                assert!(SystemTime::now() < until, "nobody has waited for it, and yet it has ended");
                std::thread::sleep(Duration::from_millis(5));
            }
            child.wait().unwrap();
        }
    }

    #[test]
    fn there_is_nobody_with_such_an_id() {
        for id in [i32::MAX as u32, i32::MAX as u32 + 1, u32::MAX] {
            assert_eq!(Mac.find(id), None);
        }
    }

    #[test]
    fn its_user_is_the_owner_of_what_it_makes() {
        use std::os::unix::fs::MetadataExt;
        let file = std::env::temp_dir().join(format!("nr-user-{}", std::process::id()));
        std::fs::write(&file, "").unwrap();
        assert_eq!(Mac.user().unwrap(), std::fs::metadata(&file).unwrap().uid());
        std::fs::remove_file(file).unwrap();
    }
}
