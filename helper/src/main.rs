use notch_remote::{
    bridge::{self, Version},
    catalogue,
    folder::Folder,
    hook::{self, Agent},
    interrupt, mode, notice,
    pace::Pace,
    process::{self, ProcFolder, Processes, System},
    stop,
};
use std::env;
use std::fs::File;
use std::io::{self, Write};
use std::os::fd::AsFd;
use std::process::ExitCode;

/// Counts the helpers that have been given out. Whoever changes what one does raises it here and in `Sources/RemoteHosts/HelperStart.swift`:
/// then the hub offers to put the new one in the place of the old.
const NUMBER: u32 = 9;

/// The hub reads these.
const WRONG_WORDS: u8 = 2;
const OTHER_VERSION: u8 = 3;
/// The folder could be reached into by others, or no socket can be made in it.
const NO_PLACE: u8 = 4;

/// `hook` for Claude, with `--patience <seconds>` where its plugin says so, `hook --stopped` for its turns that were stopped, `hook --interrupted` for those that were broken off, `hook --mode` for how its sessions work, or `hook codex`, `bridge <version>`, `catalogue`, which lays out the plugin, or `version`, which tells the number. A last word may name what stands for `/proc`; the settings of a project cannot reach it here.
fn main() -> ExitCode {
    let words: Vec<String> = env::args().skip(1).collect();
    let words: Vec<&str> = words.iter().map(String::as_str).collect();
    let system = |rest: &[&str]| -> Box<dyn System> {
        match rest.first() {
            Some(folder) => Box::new(ProcFolder::new(folder.into())),
            None => process::here(),
        }
    };
    match words[..] {
        ["hook", "codex", ref rest @ ..] => ask(&hook::CODEX, &*system(rest)),
        ["hook", "--patience", seconds, ref rest @ ..] => ask(&seconds.parse().map_or(hook::CLAUDE, hook::claude_waiting), &*system(rest)),
        ["hook", "--stopped", ref rest @ ..] => tell(stop::left, &*system(rest)),
        ["hook", "--interrupted", ref rest @ ..] => tell(interrupt::left, &*system(rest)),
        ["hook", "--mode", ref rest @ ..] => tell(mode::left, &*system(rest)),
        ["hook", ref rest @ ..] => ask(&hook::CLAUDE, &*system(rest)),
        ["bridge", version, ref rest @ ..] => match Version::of(version) {
            Some(version) => code(serve(version, system(rest))),
            None => OTHER_VERSION.into(),
        },
        ["bridge"] => OTHER_VERSION.into(),
        ["catalogue", ref rest @ ..] => code(lay_out(&*system(rest))),
        ["version", ..] => code(writeln!(io::stdout(), "{NUMBER}")),
        _ => WRONG_WORDS.into(),
    }
}

fn code(result: io::Result<()>) -> ExitCode {
    if result.is_ok() { ExitCode::SUCCESS } else { NO_PLACE.into() }
}

fn lay_out(processes: &dyn Processes) -> io::Result<()> {
    let home = env::home_dir().ok_or(io::ErrorKind::NotFound)?;
    catalogue::write(&Folder::make(&home, processes)?)
}

fn serve(version: Version, system: Box<dyn System>) -> io::Result<()> {
    let home = env::home_dir().ok_or(io::ErrorKind::NotFound)?;
    bridge::run(io::stdin(), io::stdout(), &home, system, version, Pace::default())
}

/// Never fails, and prints nothing: whoever is not there is not told.
fn tell(left: fn(&notice::Fields) -> Option<String>, processes: &dyn Processes) -> ExitCode {
    let _ = env::home_dir().and_then(|home| notice::tell(io::stdin(), &home, processes, left));
    ExitCode::SUCCESS
}

/// Never fails: an agent would take that for a word of its hook.
fn ask(agent: &Agent, processes: &dyn Processes) -> ExitCode {
    let answer = env::home_dir().and_then(|home| hook::ask(io::stdin(), &home, processes, agent, |name| env::var_os(name)));
    // In one piece: a cut answer is no answer to an agent. `stdout` itself would write line by line.
    if let Some(answer) = answer
        && let Ok(output) = io::stdout().as_fd().try_clone_to_owned()
    {
        let _ = File::from(output).write(&answer);
    }
    ExitCode::SUCCESS
}
