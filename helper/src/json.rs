//! As much of JSON as is needed to pick a few fields out of a line. Each value is passed on as it was written, and read on the Mac.

/// The fields of an object, each with its value. `None` for what is no object from its first to its last letter.
pub fn fields(text: &[u8]) -> Option<Vec<(&[u8], &[u8])>> {
    let mut rest = Rest(text);
    let mut found = Vec::new();
    rest.take(b'{')?;
    if rest.take(b'}').is_none() {
        loop {
            let name = rest.string()?;
            rest.take(b':')?;
            found.push((&name[1..name.len() - 1], rest.value()?));
            if rest.take(b',').is_none() {
                rest.take(b'}')?;
                break;
            }
        }
    }
    rest.next().is_none().then_some(found)
}

/// The first field with this name, which must have no sign in it that JSON writes in another way.
pub fn value<'a>(fields: &[(&[u8], &'a [u8])], name: &str) -> Option<&'a [u8]> {
    fields.iter().find(|(other, _)| *other == name.as_bytes()).map(|(_, value)| *value)
}

/// The same, where it is a text, with its quotation marks.
pub fn text<'a>(fields: &[(&[u8], &'a [u8])], name: &str) -> Option<&'a str> {
    let text = std::str::from_utf8(value(fields, name)?).ok()?;
    (text.starts_with('"') && !text.contains(|sign: char| sign < ' ')).then_some(text)
}

/// What a text says, without its quotation marks. `None` for half of a character.
pub fn plain(text: &str) -> Option<String> {
    let mut signs = text.strip_prefix('"')?.strip_suffix('"')?.chars();
    let mut units: Vec<u16> = Vec::new();
    while let Some(sign) = signs.next() {
        let sign = if sign == '\\' {
            signs.next()?
        } else {
            units.extend_from_slice(sign.encode_utf16(&mut [0; 2]));
            continue;
        };
        units.push(match sign {
            '"' | '\\' | '/' => sign as u16,
            'b' => 8,
            'f' => 12,
            'n' => 10,
            'r' => 13,
            't' => 9,
            'u' => {
                let number: String = signs.by_ref().take(4).collect();
                (number.len() == 4 && number.bytes().all(|digit| digit.is_ascii_hexdigit()))
                    .then(|| u16::from_str_radix(&number, 16).ok())??
            }
            _ => return None,
        });
    }
    String::from_utf16(&units).ok()
}

struct Rest<'a>(&'a [u8]);

impl<'a> Rest<'a> {
    /// What comes after the space, if anything does.
    fn next(&mut self) -> Option<u8> {
        self.0 = self.0.trim_ascii_start();
        self.0.first().copied()
    }

    fn take(&mut self, sign: u8) -> Option<()> {
        (self.next()? == sign).then(|| self.0 = &self.0[1..])
    }

    /// Up to `size`, taken off.
    fn split(&mut self, size: usize) -> &'a [u8] {
        let (first, rest) = self.0.split_at(size);
        self.0 = rest;
        first
    }

    fn string(&mut self) -> Option<&'a [u8]> {
        (self.next()? == b'"').then_some(())?;
        Some(self.split(string_end(self.0)?))
    }

    /// Of an object or a list only the end is looked for, with a number for its depth: whoever nests without end gets no room for it.
    fn value(&mut self) -> Option<&'a [u8]> {
        match self.next()? {
            b'"' => self.string(),
            b'{' | b'[' => {
                let (mut at, mut depth) = (0, 0usize);
                loop {
                    match self.0.get(at)? {
                        b'"' => at += string_end(&self.0[at..])? - 1,
                        b'{' | b'[' => depth += 1,
                        b'}' | b']' => depth -= 1,
                        _ => {}
                    }
                    at += 1;
                    if depth == 0 {
                        return Some(self.split(at));
                    }
                }
            }
            _ => {
                let end = self.0.iter().position(|byte| b",}] \t\r\n".contains(byte))?;
                (end > 0).then(|| self.split(end))
            }
        }
    }
}

/// Behind the quotation mark that ends what this begins with.
fn string_end(text: &[u8]) -> Option<usize> {
    let mut at = 1;
    loop {
        match text.get(at)? {
            b'"' => return Some(at + 1),
            b'\\' => at += 2,
            _ => at += 1,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(text: &str) -> Option<Vec<(String, String)>> {
        let plain = |part: &[u8]| String::from_utf8(part.to_vec()).unwrap();
        Some(fields(text.as_bytes())?.into_iter().map(|(name, value)| (plain(name), plain(value))).collect())
    }

    #[test]
    fn gives_each_value_as_it_was_written() {
        let text = r#" { "a" : "b\"},{" , "c":{"d":["}",1,{}]}, "e":-1.5e3,"f":null ,"":[] } "#;
        let expected = [("a", r#""b\"},{""#), ("c", r#"{"d":["}",1,{}]}"#), ("e", "-1.5e3"), ("f", "null"), ("", "[]")];
        assert_eq!(read(text).unwrap(), expected.map(|(name, value)| (name.to_string(), value.to_string())));
        assert_eq!(read("{}").unwrap(), []);
        assert_eq!(read(r#"{"a":"\\"}"#).unwrap()[0].1, r#""\\""#);
    }

    #[test]
    fn what_is_no_whole_object_is_none() {
        for text in [
            "",
            "[]",
            "7",
            "{",
            r#"{"a""#,
            r#"{"a":"#,
            r#"{"a":1"#,
            r#"{"a":1,"#,
            r#"{"a":1,}"#,
            r#"{"a":}"#,
            r#"{a:1}"#,
            r#"{"a" 1}"#,
            r#"{"a":1 2}"#,
            r#"{"a":1}x"#,
            r#"{"a":"b}"#,
            r#"{"a":"b\"#,
            r#"{"a":[1}"#,
            r#"{"a":["]}"#,
            r#"{"a":]}"#,
        ] {
            assert_eq!(read(text), None, "{text}");
        }
    }

    #[test]
    fn however_deep_it_is_it_takes_no_room() {
        let deep = format!(r#"{{"a":{}{}}}"#, "[".repeat(1_000_000), "]".repeat(1_000_000));
        assert_eq!(read(&deep).unwrap()[0].1.len(), 2_000_000);
        assert_eq!(read(&deep[..1_000_000]), None);
    }

    #[test]
    fn says_what_a_text_says() {
        let written = r#""a\"\\\/\b\f\n\r\t\u00e9\ud83d\ude42é""#;
        assert_eq!(plain(written).unwrap(), "a\"\\/\u{8}\u{c}\n\r\té🙂é");
        assert_eq!(plain("\"\"").unwrap(), "");
        for text in ["", "a", "\"", r#""\x""#, r#""\u12""#, r#""\u+123""#, r#""\ud800""#, r#""\""#] {
            assert_eq!(plain(text), None, "{text}");
        }
    }

    #[test]
    fn only_a_text_is_a_text() {
        let all = fields(b"{\"a\":\"x\",\"b\":7,\"c\":\"\n\",\"d\":\"\xFF\",\"a\":\"y\"}").unwrap();
        assert_eq!(text(&all, "a"), Some("\"x\""));
        for name in ["b", "c", "d", "e"] {
            assert_eq!(text(&all, name), None, "{name}");
        }
        assert_eq!(value(&all, "b"), Some(&b"7"[..]));
    }
}
