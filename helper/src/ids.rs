//! Names that nobody can guess and that never come twice.

use crate::frame::Id;
use std::fs::File;
use std::io::{self, Read};

pub fn fresh() -> io::Result<Id> {
    let mut id = Id::default();
    File::open("/dev/urandom")?.read_exact(&mut id)?;
    Ok(id)
}

/// A short one for a file: the path of a socket has room for some hundred bytes, and a home folder may need most of them.
pub fn file_name() -> io::Result<String> {
    Ok(fresh()?[..4].iter().map(|byte| format!("{byte:02x}")).collect())
}
