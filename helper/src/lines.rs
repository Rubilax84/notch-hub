//! The lines of a file that somebody writes on, each once it is finished. Only its beginning is kept, and where it stands.

use std::fs::File;
use std::io::{self, BufRead, BufReader, Seek, SeekFrom};
use std::ops::Range;

const CHUNK: usize = 262_144;
/// The time and the kind of a line stand well within this.
pub const BEGINNING: usize = 256;

#[derive(Default)]
pub struct Lines {
    offset: u64,
    /// The line that is not finished yet: its beginning, and where that is in the file.
    line: Vec<u8>,
    start: u64,
}

impl Lines {
    /// Up to where the file has been read.
    pub fn offset(&self) -> u64 {
        self.offset
    }

    /// Hands on each line that has been finished since the last time.
    pub fn read_on(&mut self, file: &File, mut take: impl FnMut(&[u8], Range<u64>)) -> io::Result<()> {
        // Piece by piece: a long session has hundreds of megabytes.
        let mut reader = BufReader::with_capacity(CHUNK, file);
        reader.seek(SeekFrom::Start(self.offset))?;
        loop {
            let piece = reader.fill_buf()?;
            let size = piece.len();
            if size == 0 {
                return Ok(());
            }
            self.take(piece, &mut take);
            reader.consume(size);
        }
    }

    fn take(&mut self, mut piece: &[u8], take: &mut impl FnMut(&[u8], Range<u64>)) {
        while let Some(end) = line_end(piece) {
            self.begin(&piece[..end - 1]);
            self.offset += end as u64;
            take(&self.line, self.start..self.offset - 1);
            self.line.clear();
            self.start = self.offset;
            piece = &piece[end..];
        }
        self.begin(piece);
        self.offset += piece.len() as u64;
    }

    fn begin(&mut self, part: &[u8]) {
        let room = BEGINNING - self.line.len();
        self.line.extend(&part[..part.len().min(room)]);
    }
}

/// Behind the first line that ends in this. A session has millions of letters: this looks at many at once.
fn line_end(piece: &[u8]) -> Option<usize> {
    let mut rest = piece;
    let end = rest.skip_until(b'\n').unwrap_or(0);
    piece[..end].ends_with(b"\n").then_some(end)
}
