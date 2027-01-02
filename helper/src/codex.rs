//! The sessions of Codex, by the files that its running processes hold open. Codex itself is not asked anything.
//! Facts alone are told: which of them are shown, and how, is decided on the Mac.

use crate::frame::LIST_ROOM;
use crate::process::{Program, System};
use crate::rollout::Rollout;
use crate::thread_names::ThreadNames;
use std::collections::BTreeMap;
use std::fs;
use std::io;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};

const MOST: usize = 200;

/// Remembers how far it has read.
#[derive(Default)]
pub struct Codex {
    rollouts: BTreeMap<PathBuf, Rollout>,
    names: ThreadNames,
}

impl Codex {
    /// How many processes there are and each of them, and then what each rollout tells. An error when it cannot be said now which there are.
    pub fn list(&mut self, system: &dyn System) -> io::Result<Vec<u8>> {
        let (user, mut programs) = (system.user()?, system.running("codex")?);
        programs.truncate(MOST);
        let mut held = BTreeMap::new();
        let mut list = (programs.len() as u16).to_be_bytes().to_vec();
        let mut unseen = Vec::new();
        for program in &programs {
            list.extend(process_entry(program));
            match system.open_files(program.id) {
                Ok(files) => held.extend(
                    files
                        .into_iter()
                        .filter_map(|file| Some((sessions_folder(&file, user)?, file)))
                        .map(|(folder, file)| (file, (program, folder))),
                ),
                // What it holds is hidden from us: then nobody may say that it holds nothing.
                Err(error) if error.kind() == io::ErrorKind::PermissionDenied => unseen.push(session_entry(program.id, false, "")),
                Err(_) => {} // it has just ended
            }
        }
        self.rollouts.retain(|file, _| held.contains_key(file));
        let told = held.iter().filter_map(|(file, (holder, folder))| self.tell(file, holder, folder));
        for entry in unseen.into_iter().chain(told).take(MOST) {
            // One that is too large for what is left must not keep out the others.
            if list.len() + entry.len() <= LIST_ROOM {
                list.extend(entry);
            }
        }
        Ok(list)
    }

    /// `None` for one that has just begun, and for the one in which Codex reviews requests itself.
    fn tell(&mut self, file: &Path, holder: &Program, folder: &Path) -> Option<Vec<u8>> {
        let rollout = self.rollouts.entry(file.to_owned()).or_default();
        let _ = rollout.read_on(file); // what is known of it stays, until it can be read again
        let Some(head) = &rollout.head else {
            return (!rollout.is_just_begun).then(|| session_entry(holder.id, false, ""));
        };
        // Codex's own part in the session that is reviewed, and no work of its own.
        if head.is_reviewer {
            return None;
        }
        let title = self.names.name(&head.id, folder);
        let mut fields = vec![format!("\"id\":{},\"cwd\":{}", head.id, head.folder)];
        for (name, value) in [
            ("source", head.source.as_deref()),
            ("since", rollout.turns.since.as_deref()),
            ("title", title),
            ("result", rollout.turns.result.as_deref()),
        ] {
            fields.extend(value.map(|value| format!("\"{name}\":{value}")));
        }
        fields.extend(rollout.stopped.map(|word| format!("\"stopped\":\"{word}\"")));
        // Always there, so that the hub knows that somebody looks.
        fields.push(format!("\"command\":{}", holder.command.unwrap_or(0)));
        Some(session_entry(holder.id, rollout.turns.is_working, &format!("{{{}}}", fields.join(","))))
    }
}

fn process_entry(program: &Program) -> Vec<u8> {
    let flags = u8::from(program.has_terminal) | u8::from(program.is_on_its_own) << 1;
    [&program.id.to_be_bytes()[..], &[flags], &program.started.unwrap_or(0).to_be_bytes()].concat()
}

/// `text` is empty where nothing could be made out.
fn session_entry(holder: u32, is_working: bool, text: &str) -> Vec<u8> {
    let length = text.len() as u32; // of a few short texts
    [&holder.to_be_bytes()[..], &[u8::from(is_working)], &length.to_be_bytes(), text.as_bytes()].concat()
}

/// The folder `sessions` that a rollout lies in, `None` for any other file. It has to be an ordinary one of this user, and no link.
fn sessions_folder(file: &Path, user: u32) -> Option<PathBuf> {
    let name = file.file_name()?.to_str()?;
    if !name.starts_with("rollout-") || !name.ends_with(".jsonl") {
        return None;
    }
    let folder = file.ancestors().skip(1).find(|folder| folder.file_name().is_some_and(|name| name == "sessions"))?;
    let facts = fs::symlink_metadata(file).ok()?;
    (facts.is_file() && facts.uid() == user).then(|| folder.to_owned())
}
