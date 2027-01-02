//! The record an agent keeps of a session, one JSON object to a line, looked through from its end: what counts is what was written last.
//! `Sources/SystemWatch/LinesFromTheEnd.swift` does the same on the Mac.

use crate::bytes::place;
use std::fs::{self, File};
use std::os::unix::fs::{FileExt, MetadataExt};

/// How far back is looked. Much may have been read since.
const FARTHEST: u64 = 16 * 1_048_576;
const PIECE: u64 = 1_048_576;

/// `None` for what is no such record of this user. The path comes from a hook, which anybody may have called.
pub fn open(path: &str, user: u32) -> Option<File> {
    if !path.starts_with('/') || !path.ends_with(".jsonl") {
        return None;
    }
    // Of a link this tells that it is one. Opening a pipe would wait for somebody to write into it.
    let facts = fs::symlink_metadata(path).ok()?;
    if facts.is_file() && facts.uid() == user { File::open(path).ok() } else { None }
}

/// What `read` makes of the last line with this mark that it makes anything of. The others are only looked through for the mark.
pub fn last<Found, const LENGTH: usize>(file: &File, mark: &[u8; LENGTH], read: impl Fn(&[u8]) -> Option<Found>) -> Option<Found> {
    let mut place_in_file = file.metadata().ok()?.len();
    let first = place_in_file.saturating_sub(FARTHEST);
    let mut rest = Vec::new(); // of the line whose beginning is still to come
    while place_in_file > first {
        let size = PIECE.min(place_in_file - first);
        place_in_file -= size;
        let mut piece = vec![0; size as usize];
        file.read_exact_at(&mut piece, place_in_file).ok()?;
        piece.append(&mut rest);
        let begins = if place_in_file == 0 { 0 } else { piece.iter().position(|byte| *byte == b'\n').map_or(piece.len(), |end| end + 1) };
        // The line that is cut ends before this one begins, or is all there is.
        let lines = piece[begins..].rsplit(|byte| *byte == b'\n').filter(|line| place(line, mark).is_some());
        if let Some(found) = lines.filter_map(&read).next() {
            return Some(found);
        }
        piece.truncate(begins);
        rest = piece;
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;
    use std::path::{Path, PathBuf};
    use std::process::Command;

    struct Folder(PathBuf);

    impl Folder {
        fn new(name: &str) -> Folder {
            let folder = std::env::temp_dir().join(format!("from-end-{name}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&folder);
            fs::create_dir_all(&folder).unwrap();
            Folder(folder)
        }

        fn write(&self, name: &str, text: &str) -> String {
            fs::write(self.0.join(name), text).unwrap();
            self.path(name)
        }

        fn path(&self, name: &str) -> String {
            self.0.join(name).display().to_string()
        }

        /// The first with an `a` in it, from the end, that is none of these.
        fn last(&self, text: &str, but: &[&str]) -> Option<String> {
            last(&open(&self.write("s.jsonl", text), user(&self.0)).unwrap(), b"a", |line| {
                let line = String::from_utf8(line.to_vec()).unwrap();
                assert!(line.contains('a'), "only those with the mark are read");
                (!but.contains(&&*line)).then_some(line)
            })
        }
    }

    impl Drop for Folder {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn user(path: &Path) -> u32 {
        fs::metadata(path).unwrap().uid()
    }

    #[test]
    fn it_is_the_last_one_that_is_made_something_of() {
        let folder = Folder::new("last");
        let text = "a1\na2\nb\na3\nb\n";
        assert_eq!(folder.last(text, &[]).unwrap(), "a3");
        assert_eq!(folder.last(text, &["a3"]).unwrap(), "a2");
        assert_eq!(folder.last(text, &["a1", "a2", "a3"]), None);
        assert_eq!(folder.last("b\na4", &[]).unwrap(), "a4", "without an end");
        for text in ["", "\n", "b\n\n"] {
            assert_eq!(folder.last(text, &[]), None);
        }
    }

    /// Read from the end in pieces of 1 MB: a line may lie in two of them, or in several, or begin where one does.
    #[test]
    fn lines_are_whole_wherever_they_lie() {
        let folder = Folder::new("pieces");
        for size in [0, 1, 1_048_573, 1_048_574, 1_048_575, 1_048_576, 1_048_577, 3_000_000] {
            let long = "b".repeat(size);
            assert_eq!(folder.last(&format!("a1\n{long}\n"), &[]).unwrap(), "a1", "{size}");
            assert!(folder.last(&format!("a1\na2{long}\nb\n"), &[]).unwrap() == format!("a2{long}"), "{size}");
        }
    }

    #[test]
    fn what_is_too_far_back_is_not_looked_for() {
        let (folder, most) = (Folder::new("far"), FARTHEST as usize);
        assert_eq!(folder.last(&format!("a1\n{}\n", "b".repeat(most - 3)), &[]), None, "its beginning is out of reach");
        assert_eq!(folder.last(&format!("x\na1\n{}\n", "b".repeat(most - 5)), &[]).unwrap(), "a1", "the end of the line before is within");
    }

    #[test]
    fn only_a_plain_file_of_this_user_by_its_whole_path_is_opened() {
        let folder = Folder::new("open");
        let (good, user) = (folder.write("s.jsonl", "a"), user(&folder.0));
        assert!(open(&good, user).is_some());
        assert!(open(&good, user + 1).is_none(), "of another");
        let up = format!("{}{}", "../".repeat(60), &good[1..]);
        assert!(Path::new(&up).exists() && open(&up, user).is_none(), "where it leads depends on who asks");
        symlink(&good, folder.path("link.jsonl")).unwrap();
        fs::create_dir(folder.path("folder.jsonl")).unwrap();
        assert!(Command::new("mkfifo").arg(folder.path("pipe.jsonl")).status().unwrap().success());
        for bad in [
            folder.write("s.json", "a"),
            folder.path("link.jsonl"),
            folder.path("none.jsonl"),
            folder.path("folder.jsonl"),
            folder.path("pipe.jsonl"),
        ] {
            assert!(open(&bad, user).is_none(), "{bad}");
        }
    }
}
