//! macOS is asked by calls of its own. These are the only ones in the helper that Rust cannot check.
#![allow(unsafe_code)]

use super::{Process, Processes, Program, Programs, is_command, is_printing};
use std::collections::BTreeMap;
use std::ffi::{OsString, c_int, c_uint, c_void};
use std::io;
use std::os::unix::ffi::OsStringExt;
use std::path::PathBuf;
use std::ptr;

pub struct Mac;

impl Processes for Mac {
    fn user(&self) -> io::Result<u32> {
        Ok(geteuid())
    }

    fn find(&self, id: u32) -> Option<Process> {
        let id = c_int::try_from(id).ok()?;
        let start = Facts::of(id)?.start();
        // One that ends just now has no arguments any more; the next list is without it.
        let all = arguments(id).unwrap_or_default();
        Some(Process { start, is_printing: is_printing(words(&all)) })
    }
}

impl Programs for Mac {
    fn running(&self, name: &str) -> io::Result<Vec<Program>> {
        let all: Vec<_> = processes(geteuid())?.into_iter().filter_map(|id| Some((id, Facts::of(id)?))).collect();
        let mut commands = BTreeMap::new();
        for (id, facts) in &all {
            if is_command(id.unsigned_abs(), facts.group(), facts.name()) {
                let latest = commands.entry(facts.parent()).or_insert(0);
                *latest = facts.start_in_milliseconds().max(*latest);
            }
        }
        let mut found: Vec<_> = all
            .into_iter()
            .filter(|(_, facts)| facts.name() == name.as_bytes())
            .map(|(id, facts)| Program {
                id: id.unsigned_abs(),
                has_terminal: facts.has_terminal(),
                is_on_its_own: facts.parent() <= 1, // launchd takes in what others have left behind
                started: Some(facts.start_in_milliseconds()),
                command: commands.get(&id.unsigned_abs()).copied(),
            })
            .collect();
        found.sort_by_key(|program| program.id);
        Ok(found)
    }

    fn open_files(&self, id: u32) -> io::Result<Vec<PathBuf>> {
        let id = c_int::try_from(id).map_err(|_| io::ErrorKind::NotFound)?;
        Ok(descriptors(id)?.into_iter().filter_map(|descriptor| path(id, descriptor)).collect())
    }
}

unsafe extern "C" {
    safe fn geteuid() -> c_uint;
    fn proc_listpids(kind: c_uint, of: c_uint, answer: *mut c_void, size: c_int) -> c_int;
    fn proc_pidinfo(id: c_int, question: c_int, argument: u64, answer: *mut c_void, size: c_int) -> c_int;
    fn proc_pidfdinfo(id: c_int, descriptor: c_int, question: c_int, answer: *mut c_void, size: c_int) -> c_int;
    fn sysctl(name: *mut c_int, words: c_uint, answer: *mut c_void, size: *mut usize, new: *mut c_void, new_size: usize) -> c_int;
}

/// A `struct proc_bsdinfo`, of which each fact is read where it stands.
struct Facts([u8; 136]);

impl Facts {
    /// `None` when it has ended, also when nobody has taken notice of that yet, and for those of other users.
    fn of(id: c_int) -> Option<Facts> {
        const PROC_PIDTBSDINFO: c_int = 3;
        let mut facts = [0; 136];
        let size = facts.len() as c_int;
        // SAFETY: at most `size` bytes are written, and `facts` has as many; any bytes are good.
        let filled = unsafe { proc_pidinfo(id, PROC_PIDTBSDINFO, 0, facts.as_mut_ptr().cast(), size) };
        (filled == size).then_some(Facts(facts))
    }

    fn parent(&self) -> u32 {
        u32::from_ne_bytes(self.at::<16, 4>())
    }

    fn name(&self) -> &[u8] {
        self.0[48..64].split(|byte| *byte == 0).next().unwrap_or_default()
    }

    fn group(&self) -> u32 {
        u32::from_ne_bytes(self.at::<100, 4>())
    }

    fn has_terminal(&self) -> bool {
        i32::from_ne_bytes(self.at::<108, 4>()) != -1 // `NODEV`
    }

    /// In whole seconds since 1970.
    fn start(&self) -> u64 {
        u64::from_ne_bytes(self.at::<120, 8>())
    }

    /// And the microseconds beside them.
    fn start_rest(&self) -> u64 {
        u64::from_ne_bytes(self.at::<128, 8>())
    }

    fn start_in_milliseconds(&self) -> u64 {
        self.start().saturating_mul(1000).saturating_add(self.start_rest() / 1000)
    }

    fn at<const PLACE: usize, const SIZE: usize>(&self) -> [u8; SIZE] {
        const { assert!(PLACE + SIZE <= 136) };
        std::array::from_fn(|index| self.0[PLACE + index])
    }
}

/// The ids of all processes of a user.
fn processes(user: c_uint) -> io::Result<Vec<c_int>> {
    const PROC_UID_ONLY: c_uint = 4;
    // SAFETY: without a place for the answer only its size is told.
    let room = unsafe { proc_listpids(PROC_UID_ONLY, user, ptr::null_mut(), 0) };
    if room <= 0 {
        return Err(io::Error::last_os_error());
    }
    // Some may begin between the two calls.
    let mut ids = vec![0 as c_int; room as usize / size_of::<c_int>() + 32];
    let size = size_of_val(&ids[..]) as c_int;
    // SAFETY: at most `size` bytes are written, and `ids` has as many; any bytes are good numbers.
    let filled = unsafe { proc_listpids(PROC_UID_ONLY, user, ids.as_mut_ptr().cast(), size) };
    if filled <= 0 {
        return Err(io::Error::last_os_error());
    }
    ids.truncate(filled as usize / size_of::<c_int>());
    Ok(ids)
}

/// The numbers under which a process has files open: no sockets, pipes and the like.
fn descriptors(id: c_int) -> io::Result<Vec<c_int>> {
    const PROC_PIDLISTFDS: c_int = 1;
    const PROX_FDTYPE_VNODE: c_int = 1;
    // SAFETY: without a place for the answer only its size is told.
    let room = unsafe { proc_pidinfo(id, PROC_PIDLISTFDS, 0, ptr::null_mut(), 0) };
    if room <= 0 {
        return Err(io::Error::last_os_error());
    }
    // Each a `struct proc_fdinfo`: the number and what kind of thing it is.
    let mut all = vec![[0 as c_int; 2]; room as usize / size_of::<[c_int; 2]>()];
    let size = size_of_val(&all[..]) as c_int;
    // SAFETY: at most `size` bytes are written, and `all` has as many; any bytes are good numbers.
    let filled = unsafe { proc_pidinfo(id, PROC_PIDLISTFDS, 0, all.as_mut_ptr().cast(), size) };
    if filled <= 0 {
        return Err(io::Error::last_os_error());
    }
    all.truncate(filled as usize / size_of::<[c_int; 2]>());
    Ok(all.into_iter().filter(|[_, kind]| *kind == PROX_FDTYPE_VNODE).map(|[descriptor, _]| descriptor).collect())
}

/// `None` when it has been closed meanwhile, and for one that has no name any more.
fn path(id: c_int, descriptor: c_int) -> Option<PathBuf> {
    const PROC_PIDFDVNODEPATHINFO: c_int = 2;
    /// Where the path stands in a `struct vnode_fdinfowithpath`.
    const PATH: usize = 176;
    let mut facts = [0u8; 1200];
    let size = facts.len() as c_int;
    // SAFETY: at most `size` bytes are written, and `facts` has as many; any bytes are good.
    let filled = unsafe { proc_pidfdinfo(id, descriptor, PROC_PIDFDVNODEPATHINFO, facts.as_mut_ptr().cast(), size) };
    let path = facts[PATH..].split(|byte| *byte == 0).next().filter(|path| filled == size && !path.is_empty())?;
    Some(OsString::from_vec(path.to_vec()).into())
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
            assert!(Mac.open_files(id).is_err());
        }
    }

    /// This very program, which is no other than itself.
    #[test]
    fn finds_a_program_by_its_name_and_the_files_it_holds() {
        let me = std::process::id();
        let name = String::from_utf8(Facts::of(me as c_int).unwrap().name().to_vec()).unwrap();
        assert!(!name.is_empty() && std::env::current_exe().unwrap().file_name().unwrap().to_str().unwrap().starts_with(&name));
        let found = Mac.running(&name).unwrap().into_iter().find(|program| program.id == me).unwrap();
        let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;
        assert!((now - 600_000..=now).contains(&found.started.unwrap()), "{found:?}");
        assert!(!found.is_on_its_own, "{found:?}");
        assert!(Mac.running("nobody has this").unwrap().is_empty());

        let place = std::fs::canonicalize(std::env::temp_dir()).unwrap().join(format!("nr-held-{me}"));
        assert!(!Mac.open_files(me).unwrap().contains(&place));
        let file = std::fs::File::create(&place).unwrap();
        assert!(Mac.open_files(me).unwrap().contains(&place));
        drop(file);
        assert!(!Mac.open_files(me).unwrap().contains(&place));
        std::fs::remove_file(place).unwrap();
    }

    #[test]
    fn a_command_leads_a_group_of_its_own() {
        use std::os::unix::process::CommandExt;
        let me = std::process::id();
        let name = String::from_utf8(Facts::of(me as c_int).unwrap().name().to_vec()).unwrap();
        let latest = || Mac.running(&name).unwrap().into_iter().find(|program| program.id == me).unwrap().command;
        let before = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_millis() as u64;
        // Other tests start children too, but none that leads a group.
        let mut helper = Command::new("/bin/sleep").arg("60").spawn().unwrap();
        assert_eq!(latest(), None);
        let mut command = Command::new("/bin/sleep").arg("60").process_group(0).spawn().unwrap();
        let began = latest().unwrap();
        assert!(began >= before && began <= before + 20_000, "{began} {before}");
        for child in [&mut helper, &mut command] {
            child.kill().unwrap();
            child.wait().unwrap();
        }
        assert_eq!(latest(), None);
    }

    /// One with a terminal of its own, made by `script`, and one that was left behind by whoever started it.
    #[test]
    fn tells_a_terminal_from_none_and_who_was_left_behind() {
        // Others may sleep as well, but not for as long as this.
        let long = format!("60.{}", std::process::id());
        let look = |expected: (bool, bool)| {
            let until = SystemTime::now() + Duration::from_secs(20);
            loop {
                let mut found = Mac.running("sleep").unwrap();
                found.retain(|one| words(&arguments(one.id as c_int).unwrap_or_default()).any(|word| word == long.as_bytes()));
                if let [one] = &found[..]
                    && (one.has_terminal, one.is_on_its_own) == expected
                {
                    return one.id;
                }
                assert!(SystemTime::now() < until, "{expected:?}: {found:?}");
                std::thread::sleep(Duration::from_millis(5));
            }
        };
        let end = |id: u32| {
            Command::new("/bin/kill").arg(id.to_string()).status().unwrap();
            while Mac.find(id).is_some() {
                std::thread::sleep(Duration::from_millis(5));
            }
        };
        let mut in_terminal = Command::new("/usr/bin/script")
            .args(["-q", "/dev/null"])
            .args(["/bin/sleep", &long])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .spawn()
            .unwrap();
        end(look((true, false)));
        in_terminal.wait().unwrap();
        // The shell ends at once, and `launchd` has what it began. Without a session of its own it would keep the terminal of this test.
        let text = "use POSIX; fork and exit; POSIX::setsid(); exec @ARGV";
        Command::new("/usr/bin/perl").args(["-e", text]).args(["/bin/sleep", &long]).stdin(Stdio::null()).status().unwrap();
        end(look((false, true)));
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
