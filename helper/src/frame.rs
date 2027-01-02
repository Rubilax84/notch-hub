//! One message between the helper, a hook and the hub: length, kind, id, payload.

use std::io::{self, Read, Write};

/// Ids are made once for each request. All zeros where a message is about no request.
pub type Id = [u8; 16];
pub const NOBODY: Id = [0; 16];

/// All that comes after the length.
pub const MOST: usize = 1_048_576 + 65_536;
/// Kind and id.
const HEAD: usize = 17;
/// Room for a payload.
pub const ROOM: usize = MOST - HEAD;
/// The same for a list, before which stands the time at which it is told.
pub const LIST_ROOM: usize = ROOM - size_of::<u64>();

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Kind {
    Hello = b'H',
    Request = b'R',
    /// The asker has left.
    Left = b'C',
    /// The answer was written whole.
    Delivered = b'D',
    /// There is nobody with that id to answer.
    NotOpen = b'G',
    Sessions = b'S',
    /// Those of an agent that has them in files its processes hold open. Only for a hub that speaks version 2.
    HeldSessions = b'X',
    /// A hook of Claude tells that a turn has ended by an error or was broken off, or how a session works. It is about no request, and nobody waits. Only for a hub that speaks version 3.
    Notice = b'E',
    /// Another helper has taken the place of this one.
    TakenOver = b'T',
    Alive = b'P',
    Answer = b'A',
    LetGo = b'L',
}

impl Kind {
    fn of(byte: u8) -> Option<Kind> {
        use Kind::*;
        [Hello, Request, Left, Delivered, NotOpen, Sessions, HeldSessions, Notice, TakenOver, Alive, Answer, LetGo]
            .into_iter()
            .find(|kind| *kind as u8 == byte)
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Frame {
    pub kind: Kind,
    pub id: Id,
    pub payload: Vec<u8>,
}

impl Frame {
    /// `None` when the payload has no room.
    pub fn new(kind: Kind, id: Id, payload: Vec<u8>) -> Option<Frame> {
        (payload.len() <= ROOM).then_some(Frame { kind, id, payload })
    }

    /// One that says all by its kind.
    pub fn bare(kind: Kind, id: Id) -> Frame {
        Frame { kind, id, payload: Vec::new() }
    }

    pub fn bytes(&self) -> Vec<u8> {
        let length = (HEAD + self.payload.len()) as u32;
        [&length.to_be_bytes()[..], &[self.kind as u8], &self.id, &self.payload].concat()
    }

    /// In one piece, so that nothing gets between the parts of it.
    pub fn write(&self, to: &mut impl Write) -> io::Result<()> {
        to.write_all(&self.bytes())?;
        to.flush()
    }

    /// `None` at an end between two messages. An end within one, a wrong length and an unknown kind are errors.
    pub fn read(from: &mut impl Read) -> io::Result<Option<Frame>> {
        let mut length = [0; 4];
        if from.read(&mut length[..1])? == 0 {
            return Ok(None);
        }
        from.read_exact(&mut length[1..])?;
        let length = u32::from_be_bytes(length) as usize;
        if !(HEAD..=MOST).contains(&length) {
            return Err(io::ErrorKind::InvalidData.into());
        }
        let mut head = [0; HEAD];
        from.read_exact(&mut head)?;
        let kind = Kind::of(head[0]).ok_or(io::ErrorKind::InvalidData)?;
        let mut id = NOBODY;
        id.copy_from_slice(&head[1..]);
        // Room is taken as it comes, not as it is promised.
        let mut payload = Vec::new();
        if from.take((length - HEAD) as u64).read_to_end(&mut payload)? < length - HEAD {
            return Err(io::ErrorKind::UnexpectedEof.into());
        }
        Ok(Some(Frame { kind, id, payload }))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(bytes: &[u8]) -> Result<Option<Frame>, io::ErrorKind> {
        Frame::read(&mut &bytes[..]).map_err(|error| error.kind())
    }

    /// The same bytes stand in the tests of the hub.
    #[test]
    fn looks_like_this() {
        let frame = Frame::new(Kind::Request, *b"0123456789abcdef", b"\0{}".to_vec()).unwrap();
        assert_eq!(frame.bytes(), b"\0\0\0\x14R0123456789abcdef\0{}");
        assert_eq!(read(&frame.bytes()), Ok(Some(frame)));
    }

    #[test]
    fn every_kind_is_read_back_as_itself() {
        for byte in 0..=u8::MAX {
            let known = b"HRCDGSXETPAL".contains(&byte);
            assert_eq!(Kind::of(byte).map(|kind| kind as u8), known.then_some(byte));
        }
        assert_eq!(read(&[&[0, 0, 0, 17, b'Y'][..], &NOBODY].concat()), Err(io::ErrorKind::InvalidData));
    }

    #[test]
    fn an_end_counts_only_between_two() {
        let whole = Frame::bare(Kind::Alive, NOBODY).bytes();
        assert_eq!(read(b""), Ok(None));
        for cut in 1..whole.len() {
            assert_eq!(read(&whole[..cut]), Err(io::ErrorKind::UnexpectedEof), "{cut}");
        }
        let long = Frame::new(Kind::Answer, NOBODY, vec![1; 9]).unwrap().bytes();
        assert_eq!(read(&long[..long.len() - 1]), Err(io::ErrorKind::UnexpectedEof));
    }

    #[test]
    fn a_length_out_of_bounds_ends_it_at_once() {
        for length in [0, 16, MOST as u32 + 1, u32::MAX] {
            assert_eq!(read(&length.to_be_bytes()), Err(io::ErrorKind::InvalidData), "{length}");
        }
        assert!(Frame::new(Kind::Request, NOBODY, vec![0; ROOM + 1]).is_none());
        let largest = Frame::new(Kind::Request, NOBODY, vec![0; ROOM]).unwrap();
        assert_eq!(read(&largest.bytes()), Ok(Some(largest)));
    }
}
