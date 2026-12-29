//! The plugin as it is laid out on a server.

mod common;

use common::{Server, mode, printed};
use std::fs;
use std::os::unix::fs::MetadataExt;
use std::process::Command;

fn lay_out(server: &Server) -> Option<i32> {
    server.helper(&["catalogue"]).status().unwrap().code()
}

#[test]
fn lays_out_the_plugin_for_its_owner_alone() {
    let server = Server::new();
    let root = server.home().join(".notch-hub/claude");
    assert_eq!(lay_out(&server), Some(0));
    fs::write(root.join("plugin/hooks/hooks.json"), "old").unwrap();
    assert_eq!(lay_out(&server), Some(0)); // again, over what is there
    let hooks = fs::read_to_string(root.join("plugin/hooks/hooks.json")).unwrap();
    assert!(hooks.contains("\"timeout\": 90"), "longer than a hook waits");
    for folder in ["", ".claude-plugin", "plugin", "plugin/.claude-plugin", "plugin/hooks"] {
        assert_eq!(fs::metadata(root.join(folder)).unwrap().mode() & 0o777, 0o700, "{folder}");
        let names = fs::read_dir(root.join(folder)).unwrap().map(|entry| entry.unwrap().path());
        assert!(names.into_iter().all(|path| path.is_dir() || path.extension().unwrap() == "json"));
    }
    assert_eq!(fs::metadata(root.join("plugin/.claude-plugin/plugin.json")).unwrap().mode() & 0o777, 0o600);
}

#[test]
fn nothing_is_laid_out_where_others_could_reach() {
    let server = Server::new();
    fs::create_dir(server.home().join(".notch-hub")).unwrap();
    mode(&server.home().join(".notch-hub"), 0o755);
    assert_eq!(lay_out(&server), Some(4));
    assert!(!server.home().join(".notch-hub/claude").exists());
}

/// Word for word what Claude hands to a shell. Without the helper, as after it was taken away by hand, it must not even complain.
#[test]
fn the_hook_is_silent_without_the_helper_and_starts_it_where_it_is() {
    let server = Server::new();
    assert_eq!(lay_out(&server), Some(0));
    let hooks = fs::read_to_string(server.home().join(".notch-hub/claude/plugin/hooks/hooks.json")).unwrap();
    let line = hooks.lines().find_map(|line| line.trim().strip_prefix("\"command\": \"")).unwrap();
    let command = line.strip_suffix("\",").unwrap().replace("\\\"", "\"");
    let run = |text: &str| {
        let mut shell = Command::new("/bin/sh");
        shell.args(["-c", text]).env_clear().env("HOME", server.home());
        shell.stdin(std::process::Stdio::null()).stdout(std::process::Stdio::piped()).stderr(std::process::Stdio::piped());
        printed(shell.spawn().unwrap())
    };
    assert_eq!(run(&command), "");
    let helper = server.home().join(".notch-hub/notch-remote");
    fs::write(&helper, "#!/bin/sh\necho $$ $1\n").unwrap();
    mode(&helper, 0o700);
    assert!(run(&command).ends_with(" hook\n"));
}
