//! Where the files really are that a request names. A repository may hold a link, `NOTES.md` to `~/.bashrc`, and what is written to the one lands
//! in the other. Only here can that be seen: `Links.swift` does the same for the Mac of the hub.

use crate::json;
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;

/// The label: each path as it was given, with the places it leads to behind it, none where it says itself where it leads.
pub const LABEL: &[u8] = b"NOTCH_LINKS=";
const BETWEEN: char = '\u{1F}';
const BEHIND: char = '\u{1E}';
/// What is left out for want of room the hub says of that nobody has looked.
const ROOM: usize = 32_768;

/// The names under which tools take a path.
const FIELDS: [&str; 3] = ["file_path", "notebook_path", "path"];
/// How a patch of Codex names a file.
const HEADS: [&str; 4] = ["*** Add File: ", "*** Update File: ", "*** Delete File: ", "*** Move to: "];

/// Of one path and of one walk, as the system has it: what is longer, or goes round, nobody can open.
const LONGEST: usize = 4096;
const MOST_LINKS: usize = 40;

/// Of `request`, what the agent has said. Empty where it names no file.
pub fn told(request: &[u8], home: &Path) -> String {
    let mut told = String::new();
    for (path, folder) in paths(request) {
        let mut entry = path.clone();
        for end in ends(&path, &folder, home) {
            entry.extend([BETWEEN.to_string(), end]);
        }
        entry.push(BEHIND);
        // One with such a sign in it would be read as something else.
        let signs = entry.chars().filter(|sign| *sign < ' ').count();
        if signs == entry.matches([BETWEEN, BEHIND]).count() && !path.contains([BETWEEN, BEHIND]) && told.len() + entry.len() <= ROOM {
            told.push_str(&entry);
        }
    }
    told
}

/// Each with the folder it is told from.
fn paths(request: &[u8]) -> Vec<(String, String)> {
    let find = || {
        let fields = json::fields(request)?;
        let folder = json::plain(json::text(&fields, "cwd")?)?;
        let input = json::fields(json::value(&fields, "tool_input")?)?;
        let mut paths: Vec<String> = FIELDS.iter().filter_map(|name| json::plain(json::text(&input, name)?)).collect();
        if json::text(&fields, "tool_name") == Some("\"apply_patch\"")
            && let Some(patch) = json::text(&input, "command").and_then(json::plain)
        {
            let named =
                |line: &str| HEADS.iter().find_map(|head| line.strip_prefix(head)).map(|path| path.trim_start_matches(' ').to_owned());
            paths.extend(patch.split(['\n', '\r']).filter_map(named));
        }
        paths.dedup();
        Some(paths.into_iter().map(|path| (path, folder.clone())).collect())
    };
    find().unwrap_or_default()
}

fn ends(path: &str, folder: &str, home: &Path) -> Vec<String> {
    let whole = match path.strip_prefix('~') {
        Some(rest) if rest.is_empty() || rest.starts_with('/') => format!("{}{rest}", home.display()),
        _ if path.starts_with('/') => path.to_owned(),
        _ => format!("{folder}/{path}"),
    };
    // An agent may tidy the path up before it opens it, and then ".." is not the folder above the end of a link.
    let plain = plain(&whole);
    let mut ends: Vec<String> = [&plain, &whole].into_iter().filter_map(|path| followed(path)).filter(|end| *end != plain).collect();
    ends.dedup();
    ends
}

/// By the words of the path alone.
fn plain(path: &str) -> String {
    let mut names = Vec::new();
    for name in path.split('/').filter(|name| !matches!(*name, "" | ".")) {
        if name == ".." {
            names.pop();
        } else {
            names.push(name);
        }
    }
    // Links of macOS itself, which lead nowhere else.
    if cfg!(target_os = "macos") && matches!(names.first(), Some(&("tmp" | "var" | "etc"))) {
        names.insert(0, "private");
    }
    format!("/{}", names.join("/"))
}

/// As the system goes: name by name, so that ".." is the folder above the end of a link, and also to where nothing is yet.
fn followed(path: &str) -> Option<String> {
    let names = |path: &str| path.split('/').rev().filter(|name| !matches!(*name, "" | ".")).map(str::to_owned).collect::<Vec<_>>();
    if path.len() >= LONGEST {
        return None;
    }
    let (mut ahead, mut at, mut links) = (names(path), Vec::new(), 0);
    while let Some(name) = ahead.pop() {
        if name == ".." {
            at.pop();
            continue;
        }
        at.push(name);
        let Ok(end) = fs::read_link(format!("/{}", at.join("/"))) else { continue };
        links += 1;
        if links > MOST_LINKS {
            return None;
        }
        if end.is_absolute() {
            at.clear();
        } else {
            at.pop();
        }
        ahead.extend(names(&String::from_utf8_lossy(end.as_os_str().as_bytes())));
    }
    Some(format!("/{}", at.join("/")))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;
    use std::path::PathBuf;

    /// A home with a repository in it that holds links.
    struct Home(PathBuf);

    impl Home {
        fn new(name: &str) -> Home {
            let home = std::env::temp_dir().join(format!("links-{name}-{}", std::process::id()));
            let _ = fs::remove_dir_all(&home);
            for folder in ["repo/docs", "elsewhere"] {
                fs::create_dir_all(home.join(folder)).unwrap();
            }
            let home = home.canonicalize().unwrap();
            for (link, end) in [
                ("NOTES.md", "../.bashrc"),
                ("assets", "../elsewhere"),
                ("again.md", "NOTES.md"),
                ("round", "round"),
                ("hosts", "/srv/hosts"),
            ] {
                symlink(end, home.join("repo").join(link)).unwrap();
            }
            Home(home)
        }

        /// What is told of these paths, with `~` for the home.
        fn told(&self, tool: &str, input: &str) -> String {
            let request = format!(r#"{{"cwd":"{}/repo","tool_name":"{tool}","tool_input":{input}}}"#, self.0.display());
            told(request.as_bytes(), &self.0).replace(&*self.0.to_string_lossy(), "~").replace(BETWEEN, ">").replace(BEHIND, ";")
        }

        fn end(&self, path: &str) -> String {
            self.told("Write", &format!(r#"{{"file_path":"{path}"}}"#)).strip_prefix(path).unwrap().to_owned()
        }
    }

    impl Drop for Home {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    /// The same as in the tests of the hub.
    #[test]
    fn tells_where_a_path_leads() {
        let home = Home::new("paths");
        for (path, end) in [
            ("NOTES.md", ">~/.bashrc;"),
            ("./NOTES.md", ">~/.bashrc;"),
            ("again.md", ">~/.bashrc;"),
            ("~/repo/NOTES.md", ">~/.bashrc;"),
            ("assets/new/x", ">~/elsewhere/new/x;"),
            ("hosts", ">/srv/hosts;"),
            ("assets/../x", ">~/x;"),
            ("assets/../NOTES.md", ">~/.bashrc>~/NOTES.md;"),
            ("README.md", ";"),
            ("docs/../README.md", ";"),
            ("nothing/here", ";"),
            ("round", ";"),
            ("/tmp/x", ";"),
            ("~", ";"),
        ] {
            assert_eq!(home.end(path), end, "{path}");
        }
        let padded = format!("{}NOTES.md", "./".repeat(4000));
        assert_eq!(home.end(&padded), ">~/.bashrc;");
    }

    #[test]
    fn looks_at_every_path_that_is_named() {
        let home = Home::new("names");
        assert_eq!(home.told("NotebookEdit", r#"{"notebook_path":"NOTES.md","new_source":"path"}"#), "NOTES.md>~/.bashrc;");
        assert_eq!(home.told("Grep", r#"{"pattern":"x","path":"assets"}"#), "assets>~/elsewhere;");
        assert_eq!(home.told("Read", r#"{"file_path":"N\u004fTES.md"}"#), "NOTES.md>~/.bashrc;");
        let patch = r#"{"command":"*** Begin Patch\n*** Update File: a.md\n*** Move to:  assets/a.md\n+*** Add File: again.md\n*** Delete File: NOTES.md\n*** End Patch"}"#;
        assert_eq!(home.told("apply_patch", patch), "a.md;assets/a.md>~/elsewhere/a.md;NOTES.md>~/.bashrc;");
        assert_eq!(home.told("Bash", patch), "", "a command of a shell names no file");
    }

    #[test]
    fn what_is_not_understood_is_left_out() {
        let home = Home::new("odd");
        for input in [
            "7",
            "{}",
            r#"{"file_path":7}"#,
            r#"{"file_path":"a\nb"}"#,
            r#"{"file_path":"a\u001fb"}"#,
            r#"{"file_path":"a\u001eb"}"#,
            r#"{"file_path":"\ud800"}"#,
        ] {
            assert_eq!(home.told("Write", input), "", "{input}");
        }
        assert_eq!(told(b"junk", &home.0), "");
        let long = "a".repeat(ROOM);
        assert_eq!(home.told("Write", &format!(r#"{{"file_path":"{long}","path":"NOTES.md"}}"#)), "NOTES.md>~/.bashrc;");
    }
}
