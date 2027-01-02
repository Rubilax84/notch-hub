//! Why a turn of Codex was stopped, by the line of its rollout that says that it is over: `Sources/CodexAdapter/TurnEnding.swift` reads the same on
//! the Mac. Where an error has ended it, the line has its kind near the end.

use crate::bytes::{behind, word};
use std::fs::File;
use std::io;
use std::ops::Range;
use std::os::unix::fs::FileExt;

/// Before the kind stand the last words of the agent and those of the error, as long as they may be: nobody needs them here. What follows are times.
const LENGTH: u64 = 512;

/// One word of our own, as the hub names it (`StopCause`). `None` for a turn that came to its end. Nothing that was said goes out with it.
pub fn cause(file: &File, line: Range<u64>) -> Option<&'static str> {
    let end = last_bytes(file, line).ok()?;
    // A word, or an object of that name with the number in it that the service has answered with. Neither has a brace within a text.
    let told = behind(&end, br#""codex_error_info":"#)?.split(|byte| *byte == b'}').next()?;
    let kind = behind(told, b"\"").and_then(word);
    let number = behind(told, br#""http_status_code":"#).and_then(|rest| rest.split(|byte| !byte.is_ascii_digit()).next());
    Some(match (kind.unwrap_or_default(), number.unwrap_or_default()) {
        (b"usage_limit_exceeded" | b"rate_limit_exceeded", _) | (_, b"429") => "tooManyRequests",
        (b"unauthorized", _) | (_, b"401") => "signIn",
        (_, b"402") => "billing",
        _ => "other",
    })
}

/// Never of the line before: there an error may stand that has ended nothing.
fn last_bytes(file: &File, line: Range<u64>) -> io::Result<Vec<u8>> {
    let size = LENGTH.min(line.end - line.start);
    let mut bytes = vec![0; size as usize];
    file.read_exact_at(&mut bytes, line.end - size)?;
    Ok(bytes)
}
