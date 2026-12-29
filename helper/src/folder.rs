//! `~/.notch-hub`, where hooks and helper meet. Only its owner can enter it.

use crate::process::Processes;
use std::fs::{self, DirBuilder, Permissions};
use std::io;
use std::os::unix::fs::{DirBuilderExt, MetadataExt, PermissionsExt};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};

pub struct Folder(PathBuf);

impl Folder {
    /// The folder as it is, unless others could reach into it.
    pub fn open(home: &Path, processes: &dyn Processes) -> io::Result<Folder> {
        let path = home.join(".notch-hub");
        // Of a link this tells that it is one.
        let facts = fs::symlink_metadata(&path)?;
        if facts.is_dir() && facts.uid() == processes.user()? && facts.mode() & 0o777 == 0o700 {
            Ok(Folder(path))
        } else {
            Err(io::ErrorKind::PermissionDenied.into())
        }
    }

    pub fn make(home: &Path, processes: &dyn Processes) -> io::Result<Folder> {
        match DirBuilder::new().mode(0o700).create(home.join(".notch-hub")) {
            Err(error) if error.kind() != io::ErrorKind::AlreadyExists => Err(error),
            _ => Folder::open(home, processes),
        }
    }

    pub fn path(&self) -> &Path {
        &self.0
    }

    fn door(&self) -> PathBuf {
        self.0.join("hook.sock")
    }

    pub fn connect(&self) -> io::Result<UnixStream> {
        UnixStream::connect(self.door())
    }
}

/// The socket that hooks come to. Whoever makes a new one takes the place of the last.
pub struct Door {
    pub listener: UnixListener,
    path: PathBuf,
    mine: Place,
}

/// The number stays with a socket for as long as somebody has it open, so no later one can have the same.
type Place = (u64, u64);

#[derive(Debug, PartialEq, Eq)]
pub enum Standing {
    Mine,
    /// Another helper stands there.
    Taken,
    /// Nobody can find it any more, nor another one.
    Missing,
}

impl Door {
    /// It is made aside and then put in its place, so that there is always one to be found.
    pub fn open(folder: &Folder, name: &str) -> io::Result<Door> {
        let aside = folder.0.join(format!("hook-{name}.sock"));
        let listener = UnixListener::bind(&aside)?;
        Self::settle(listener, &aside, folder.door()).inspect_err(|_| drop(fs::remove_file(&aside)))
    }

    fn settle(listener: UnixListener, aside: &Path, path: PathBuf) -> io::Result<Door> {
        fs::set_permissions(aside, Permissions::from_mode(0o600))?;
        let mine = Self::place(aside)?;
        fs::rename(aside, &path)?;
        Ok(Door { listener, path, mine })
    }

    fn place(path: &Path) -> io::Result<Place> {
        fs::symlink_metadata(path).map(|facts| (facts.dev(), facts.ino()))
    }

    pub fn standing(&self) -> Standing {
        match Self::place(&self.path) {
            Ok(place) if place == self.mine => Standing::Mine,
            Ok(_) => Standing::Taken,
            Err(_) => Standing::Missing,
        }
    }
}

impl Drop for Door {
    fn drop(&mut self) {
        if self.standing() == Standing::Mine {
            let _ = fs::remove_file(&self.path);
        }
    }
}
