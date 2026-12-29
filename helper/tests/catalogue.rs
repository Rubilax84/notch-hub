//! The plugin as it is laid out on a server.

mod common;

use common::{Server, mode, printed};
use notch_remote::hook::{CLAUDE, CODEX};
use std::fs;
use std::os::unix::fs::MetadataExt;
use std::process::Command;

fn lay_out(server: &Server) -> Option<i32> {
    server.helper(&["catalogue"]).status().unwrap().code()
}

#[test]
fn lays_out_the_plugin_for_its_owner_alone() {
    let server = Server::new();
    assert_eq!(lay_out(&server), Some(0));
    for (agent, catalogue, manifest, patience, limit) in [
        ("claude", ".claude-plugin", ".claude-plugin", CLAUDE.patience, 90),
        ("codex", ".agents/plugins", ".codex-plugin", CODEX.patience, 30),
    ] {
        let root = server.home().join(".notch-hub").join(agent);
        fs::write(root.join("plugin/hooks/hooks.json"), "old").unwrap();
        assert_eq!(lay_out(&server), Some(0)); // again, over what is there
        let hooks = fs::read_to_string(root.join("plugin/hooks/hooks.json")).unwrap();
        assert!(hooks.contains(&format!("\"timeout\": {limit}")) && patience.as_secs() < limit, "longer than a hook waits");
        for folder in ["", catalogue, "plugin", &format!("plugin/{manifest}"), "plugin/hooks"] {
            assert_eq!(fs::metadata(root.join(folder)).unwrap().mode() & 0o777, 0o700, "{agent} {folder}");
            let names = fs::read_dir(root.join(folder)).unwrap().map(|entry| entry.unwrap().path());
            assert!(names.into_iter().all(|path| path.is_dir() || path.extension().unwrap() == "json"));
        }
        assert_eq!(fs::metadata(root.join("plugin").join(manifest).join("plugin.json")).unwrap().mode() & 0o777, 0o600);
        assert!(root.join(catalogue).join("marketplace.json").is_file());
    }
}

#[test]
fn nothing_is_laid_out_where_others_could_reach() {
    let server = Server::new();
    fs::create_dir(server.home().join(".notch-hub")).unwrap();
    mode(&server.home().join(".notch-hub"), 0o755);
    assert_eq!(lay_out(&server), Some(4));
    assert_eq!(fs::read_dir(server.home().join(".notch-hub")).unwrap().count(), 0);
}

/// Word for word what each agent hands to a shell. Without the helper, as after it was taken away by hand, it must not even complain.
#[test]
fn the_hook_is_silent_without_the_helper_and_starts_it_where_it_is() {
    let server = Server::new();
    assert_eq!(lay_out(&server), Some(0));
    let run = |text: &str| {
        let mut shell = Command::new("/bin/sh");
        shell.args(["-c", text]).env_clear().env("HOME", server.home());
        shell.stdin(std::process::Stdio::null()).stdout(std::process::Stdio::piped()).stderr(std::process::Stdio::piped());
        printed(shell.spawn().unwrap())
    };
    let helper = server.home().join(".notch-hub/notch-remote");
    for (agent, words) in [("claude", "hook"), ("codex", "hook codex")] {
        let hooks = fs::read_to_string(server.home().join(format!(".notch-hub/{agent}/plugin/hooks/hooks.json"))).unwrap();
        let line = hooks.lines().find_map(|line| line.trim().strip_prefix("\"command\": \"")).unwrap();
        let command = line.strip_suffix("\",").unwrap().replace("\\\"", "\"");
        assert_eq!(run(&command), "");
        fs::write(&helper, "#!/bin/sh\necho \"$$ $*\"\n").unwrap();
        mode(&helper, 0o700);
        let said = run(&command);
        assert_eq!(said.split_once(' ').unwrap().1, format!("{words}\n"), "{agent}");
        fs::remove_file(&helper).unwrap();
    }
}
