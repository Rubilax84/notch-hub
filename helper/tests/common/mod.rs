//! What stands for a server in the tests: a home folder and a `/proc` of its own.
#![allow(dead_code)] // each test program uses its own part

use notch_remote::frame::{Frame, Id, Kind};
use notch_remote::process::{ProcFolder, System};
use std::fs;
use std::io::{Read, Write};
use std::os::unix::fs::{MetadataExt, PermissionsExt, symlink};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::mpsc::{Receiver, channel};
use std::thread;
use std::time::{Duration, Instant, UNIX_EPOCH};

/// Longer than anything takes on a busy Mac.
pub const LONG: Duration = Duration::from_secs(30);

pub struct Server(PathBuf);

impl Server {
    pub fn new() -> Server {
        static NEXT: AtomicU32 = AtomicU32::new(0);
        // Not in the temporary folder of macOS: its path leaves too little room for a socket.
        let path = PathBuf::from(format!("/tmp/nr-{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed)));
        fs::create_dir_all(path.join("home")).unwrap();
        fs::create_dir_all(path.join("proc/self")).unwrap();
        Server(path)
    }

    pub fn home(&self) -> PathBuf {
        self.0.join("home")
    }

    pub fn proc(&self) -> PathBuf {
        self.0.join("proc")
    }

    pub fn system(&self) -> Box<dyn System> {
        Box::new(ProcFolder::new(self.proc()))
    }

    pub fn socket(&self) -> PathBuf {
        self.home().join(".notch-hub/hook.sock")
    }

    pub fn write(&self, path: &str, text: impl AsRef<[u8]>) {
        let path = self.home().join(path);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        // As a whole, so that nobody finds half of it.
        let aside = self.0.join("aside");
        fs::write(&aside, text).unwrap();
        fs::rename(&aside, path).unwrap();
    }

    pub fn starts(&self, id: u32, start: u64, words: &[&str]) {
        let folder = self.proc().join(id.to_string());
        fs::create_dir_all(&folder).unwrap();
        let line = words.iter().map(|word| format!("{word}\0")).collect::<String>();
        fs::write(folder.join("cmdline"), line).unwrap();
        fs::write(folder.join("stat"), format!("{id} (a) b) S 1 7 7 0 -1 4 1 2 3 4 5 6 7 8 20 0 1 0 {start} 1 2")).unwrap();
    }

    /// A program of this user or of another, as far as the files of Linux tell of it.
    pub fn runs(&self, program: Running) {
        let folder = self.proc().join(program.id.to_string());
        fs::create_dir_all(folder.join("fd")).unwrap();
        let Running { id, name, parent, group, terminal, start, is_ours } = program;
        let user = fs::metadata(self.proc()).unwrap().uid() + u32::from(!is_ours);
        fs::write(folder.join("status"), format!("Name:\t{name}\nUid:\t0\t{user}\t0\t0\n")).unwrap();
        fs::write(folder.join("stat"), format!("{id} ({name}) S {parent} {group} 7 {terminal} -1 4 1 2 3 4 5 6 7 8 20 0 1 0 {start} 1 2"))
            .unwrap();
    }

    /// The files that a program holds open, and no others.
    pub fn holds(&self, id: u32, files: &[&str]) {
        let folder = self.proc().join(format!("{id}/fd"));
        fs::remove_dir_all(&folder).unwrap();
        fs::create_dir(&folder).unwrap();
        for (number, file) in files.iter().enumerate() {
            symlink(self.home().join(file), folder.join(number.to_string())).unwrap();
        }
    }

    pub fn ends(&self, id: u32) {
        fs::remove_dir_all(self.proc().join(id.to_string())).unwrap();
    }

    pub fn helper(&self, words: &[&str]) -> Command {
        let mut command = self.helper_of_this_system(words);
        command.arg(self.proc());
        command
    }

    /// One that asks the computer the tests run on.
    pub fn helper_of_this_system(&self, words: &[&str]) -> Command {
        let mut command = Command::new(env!("CARGO_BIN_EXE_notch-remote"));
        command.args(words).env_clear().env("HOME", self.home());
        command.stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped());
        command
    }

    pub fn hook(&self, text: &[u8]) -> Child {
        let mut child = self.helper(&["hook"]).env("CLAUDE_CODE_ENTRYPOINT", "cli").env("SECRET", "x").spawn().unwrap();
        let _ = child.stdin.take().unwrap().write_all(text);
        child
    }
}

/// One in a terminal, begun by a shell, if nothing else is said.
pub struct Running {
    pub id: u32,
    pub name: &'static str,
    pub parent: u32,
    pub group: u32,
    pub terminal: i32,
    pub start: u64,
    pub is_ours: bool,
}

impl Running {
    pub fn codex(id: u32) -> Running {
        Running { id, name: "codex", parent: 900, group: 7, terminal: 34816, start: 5000, is_ours: true }
    }
}

impl Drop for Server {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

pub fn mode(path: &Path, mode: u32) {
    fs::set_permissions(path, fs::Permissions::from_mode(mode)).unwrap();
}

/// What a program printed, once it has ended by itself with 0.
pub fn printed(child: Child) -> String {
    let output = child.wait_with_output().unwrap();
    assert!(output.status.success(), "{output:?}");
    assert!(output.stderr.is_empty(), "{output:?}");
    String::from_utf8(output.stdout).unwrap()
}

pub fn eventually(what: &str, condition: impl Fn() -> bool) {
    let until = Instant::now() + LONG;
    while !condition() {
        assert!(Instant::now() < until, "never: {what}");
        thread::sleep(Duration::from_millis(5));
    }
}

/// The hub's end of a connection.
pub struct Hub<W: Write> {
    to: Option<W>,
    from: Receiver<Option<Frame>>,
}

impl<W: Write> Hub<W> {
    pub fn new(to: W, mut from: impl Read + Send + 'static) -> Hub<W> {
        let (tell, told) = channel();
        thread::spawn(move || {
            loop {
                let frame = Frame::read(&mut from).unwrap();
                let is_over = frame.is_none();
                if tell.send(frame).is_err() || is_over {
                    return;
                }
            }
        });
        Hub { to: Some(to), from: told }
    }

    /// The next message but signs of life and lists of sessions, `None` at the end.
    pub fn next(&self) -> Option<Frame> {
        loop {
            match self.from.recv_timeout(LONG).expect("the helper says nothing") {
                Some(frame) if matches!(frame.kind, Kind::Alive | Kind::Sessions | Kind::HeldSessions) => {}
                other => return other,
            }
        }
    }

    pub fn next_list(&self) -> Vec<u8> {
        self.next_list_of(Kind::Sessions)
    }

    pub fn next_list_of(&self, kind: Kind) -> Vec<u8> {
        loop {
            let frame = self.from.recv_timeout(LONG).expect("the helper says nothing").expect("it is over");
            if frame.kind == kind {
                let (time, list) = frame.payload.split_at(8);
                let time = UNIX_EPOCH + Duration::from_millis(u64::from_be_bytes(time.try_into().unwrap()));
                assert!(time.elapsed().unwrap() < LONG, "it is told when it is told");
                return list.to_vec();
            }
        }
    }

    /// The one message that comes next, of the kind it has to be.
    pub fn expect(&self, kind: Kind) -> (Id, Vec<u8>) {
        let frame = self.next().expect("it is over");
        assert_eq!(frame.kind, kind, "{frame:?}");
        (frame.id, frame.payload)
    }

    pub fn say(&mut self, kind: Kind, id: Id, payload: &[u8]) {
        Frame::new(kind, id, payload.to_vec()).unwrap().write(self.to.as_mut().unwrap()).unwrap();
    }

    /// Something that is no message.
    pub fn say_raw(&mut self, bytes: &[u8]) {
        self.to.as_mut().unwrap().write_all(bytes).unwrap();
    }

    /// As when `ssh` is gone.
    pub fn hang_up(&mut self) {
        self.to = None;
    }
}

/// A hook of which each step is done by hand.
pub fn asker(server: &Server) -> UnixStream {
    let mut stream = UnixStream::connect(server.socket()).unwrap();
    stream.set_read_timeout(Some(LONG)).unwrap();
    Frame::new(Kind::Request, [0; 16], b"\0x".to_vec()).unwrap().write(&mut stream).unwrap();
    stream
}

/// A helper as `ssh` starts it.
pub struct Bridge {
    pub child: Child,
    pub hub: Hub<ChildStdin>,
}

impl Bridge {
    pub fn start(server: &Server) -> Bridge {
        Bridge::of(server, server.helper(&["bridge", "1"]))
    }

    pub fn of(server: &Server, mut helper: Command) -> Bridge {
        let mut child = helper.spawn().unwrap();
        let hub = Hub::new(child.stdin.take().unwrap(), child.stdout.take().unwrap());
        assert_eq!(hub.expect(Kind::Hello).1, server.home().as_os_str().as_encoded_bytes());
        Bridge { child, hub }
    }

    /// What it ends with, at once: after a while it would also end because nobody speaks to it.
    pub fn code(&mut self) -> Option<i32> {
        let start = Instant::now();
        let code = self.child.wait().unwrap().code();
        assert!(start.elapsed() < Duration::from_secs(15));
        code
    }
}

impl Drop for Bridge {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}
