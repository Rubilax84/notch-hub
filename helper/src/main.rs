use notch_remote::{bridge, hook, pace::Pace, process::Processes};
use std::env;
use std::fs::File;
use std::io::{self, Write};
use std::os::fd::AsFd;
use std::path::PathBuf;
use std::process::ExitCode;

/// The hub reads these.
const WRONG_WORDS: u8 = 2;
const OTHER_VERSION: u8 = 3;
/// The folder could be reached into by others, or no socket can be made in it.
const NO_PLACE: u8 = 4;

/// `hook`, or `bridge <version>`. A last word may name what stands for `/proc`; the settings of a project cannot reach it here.
fn main() -> ExitCode {
    let words: Vec<String> = env::args().skip(1).collect();
    let words: Vec<&str> = words.iter().map(String::as_str).collect();
    let processes = |rest: &[&str]| Processes::new(PathBuf::from(rest.first().unwrap_or(&"/proc")));
    match words[..] {
        ["hook", ref rest @ ..] => {
            ask(processes(rest));
            ExitCode::SUCCESS
        }
        ["bridge", bridge::VERSION, ref rest @ ..] => match serve(processes(rest)) {
            Ok(()) => ExitCode::SUCCESS,
            Err(_) => NO_PLACE.into(),
        },
        ["bridge", ..] => OTHER_VERSION.into(),
        _ => WRONG_WORDS.into(),
    }
}

fn serve(processes: Processes) -> io::Result<()> {
    let home = env::home_dir().ok_or(io::ErrorKind::NotFound)?;
    bridge::run(io::stdin(), io::stdout(), &home, processes, Pace::default())
}

fn ask(processes: Processes) {
    let Some(home) = env::home_dir() else { return };
    let Some(answer) = hook::ask(io::stdin(), &home, &processes, |name| env::var_os(name), hook::PATIENCE) else { return };
    // In one piece: a cut answer is no answer to Claude. `stdout` itself would write line by line.
    if let Ok(output) = io::stdout().as_fd().try_clone_to_owned() {
        let _ = File::from(output).write(&answer);
    }
}
