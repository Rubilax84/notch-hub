//! Lines told by their bytes: a session has very many, and hardly any is worth making a text of. Within a text every quotation mark has a backslash
//! before it, so nothing that was said can look like a mark with one in it.

/// What stands behind the first place of this.
pub fn behind<'a, const LENGTH: usize>(text: &'a [u8], mark: &[u8; LENGTH]) -> Option<&'a [u8]> {
    place(text, mark).map(|start| &text[start + LENGTH..])
}

/// For each length of a mark by itself: to compare a number of bytes that is known is much quicker.
pub fn place<const LENGTH: usize>(text: &[u8], mark: &[u8; LENGTH]) -> Option<usize> {
    text.windows(LENGTH).position(|part| part == mark)
}

/// Up to the next quotation mark.
pub fn word(text: &[u8]) -> Option<&[u8]> {
    text.iter().position(|byte| *byte == b'"').map(|end| &text[..end])
}
