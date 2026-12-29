use notch_remote::{
    bridge, catalogue,
    folder::Folder,
    hook,
    pace::Pace,
    process::{self, ProcFolder, Processes},
};
use std::env;
use std::fs::File;
use std::io::{self, Write};
use std::os::fd::AsFd;
use std::process::ExitCode;

/// Counts the helpers that have been given out. Whoever changes what one does raises it here and in `Sources/RemoteHosts/HelperStart.swift`:
/// then the hub offers to put the new one in the place of the old.
const NUMBER: u32 = 2;

/// The hub reads these.
const WRONG_WORDS: u8 = 2;
const OTHER_VERSION: u8 = 3;
/// The folder could be reached into by others, or no socket can be made in it.
const NO_PLACE: u8 = 4;

/// `hook`, `bridge <version>`, `catalogue`, which lays out the plugin, or `version`, which tells the number. A last word may name what stands for `/proc`; the settings of a project cannot reach it here.
fn main() -> ExitCode {
    let words: Vec<String> = env::args().skip(1).collect();
    let words: Vec<&str> = words.iter().map(String::as_str).collect();
    let processes = |rest: &[&str]| -> Box<dyn Processes> {
        match rest.first() {
            Some(folder) => Box::new(ProcFolder::new(folder.into())),
            None => process::here(),
        }
    };
    match words[..] {
        ["hook", ref rest @ ..] => {
            ask(&*processes(rest));
            ExitCode::SUCCESS
        }
        ["bridge", bridge::VERSION, ref rest @ ..] => code(serve(processes(rest))),
        ["bridge", ..] => OTHER_VERSION.into(),
        ["catalogue", ref rest @ ..] => code(lay_out(&*processes(rest))),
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

fn serve(processes: Box<dyn Processes>) -> io::Result<()> {
    let home = env::home_dir().ok_or(io::ErrorKind::NotFound)?;
    bridge::run(io::stdin(), io::stdout(), &home, processes, Pace::default())
}

fn ask(processes: &dyn Processes) {
    let Some(home) = env::home_dir() else { return };
    let Some(answer) = hook::ask(io::stdin(), &home, processes, |name| env::var_os(name), hook::PATIENCE) else { return };
    // In one piece: a cut answer is no answer to Claude. `stdout` itself would write line by line.
    if let Ok(output) = io::stdout().as_fd().try_clone_to_owned() {
        let _ = File::from(output).write(&answer);
    }
}
