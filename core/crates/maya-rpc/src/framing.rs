//! Newline-delimited JSON-RPC framing (stdio / Unix socket).
//! Matches the Maya.app CoreClient buffered reader. No networking.

use thiserror::Error;

#[derive(Debug, Error, PartialEq, Eq)]
pub enum FramingError {
    #[error("incomplete JSON-RPC line at EOF")]
    Incomplete,
    #[error("line is not valid UTF-8")]
    InvalidUtf8,
}

#[derive(Debug, Default)]
pub struct LineBuffer {
    buf: Vec<u8>,
}

impl LineBuffer {
    pub fn new() -> Self {
        Self { buf: Vec::new() }
    }

    /// Append a read chunk. Does not require a terminating newline in `data`.
    pub fn push(&mut self, data: &[u8]) {
        self.buf.extend_from_slice(data);
    }

    /// Pop the next complete line (without the `\n`). Empty lines are skipped.
    /// `\r\n` is treated as a single delimiter.
    pub fn next_line(&mut self) -> Option<Result<String, FramingError>> {
        loop {
            let pos = self.buf.iter().position(|b| *b == b'\n')?;
            let mut line: Vec<u8> = self.buf.drain(..=pos).collect();
            line.pop(); // newline
            if line.last() == Some(&b'\r') {
                line.pop();
            }
            if line.is_empty() {
                continue;
            }
            return Some(String::from_utf8(line).map_err(|_| FramingError::InvalidUtf8));
        }
    }

    /// End of stream. Residual bytes without a newline are an incomplete frame.
    pub fn finish(self) -> Result<(), FramingError> {
        if self.buf.is_empty() {
            Ok(())
        } else {
            Err(FramingError::Incomplete)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn multiple_responses_in_one_buffer() {
        let mut b = LineBuffer::new();
        b.push(b"{\"id\":1}\n{\"id\":2}\n");
        assert_eq!(b.next_line().unwrap().unwrap(), "{\"id\":1}");
        assert_eq!(b.next_line().unwrap().unwrap(), "{\"id\":2}");
        assert!(b.next_line().is_none());
        assert!(b.finish().is_ok());
    }

    #[test]
    fn partial_response_across_chunks() {
        let mut b = LineBuffer::new();
        b.push(b"{\"id\":");
        assert!(b.next_line().is_none());
        b.push(b"3}\n{\"id\":4}\n");
        assert_eq!(b.next_line().unwrap().unwrap(), "{\"id\":3}");
        assert_eq!(b.next_line().unwrap().unwrap(), "{\"id\":4}");
    }

    #[test]
    fn eof_with_no_remainder_is_ok() {
        let mut b = LineBuffer::new();
        b.push(b"{\"ok\":true}\n");
        assert!(b.next_line().is_some());
        assert!(b.finish().is_ok());
    }

    #[test]
    fn eof_with_incomplete_line_is_error() {
        let mut b = LineBuffer::new();
        b.push(b"{\"id\":9");
        assert!(b.next_line().is_none());
        assert_eq!(b.finish(), Err(FramingError::Incomplete));
    }

    #[test]
    fn malformed_utf8_line() {
        let mut b = LineBuffer::new();
        b.push(&[0xff, 0xfe, b'\n']);
        assert_eq!(b.next_line().unwrap(), Err(FramingError::InvalidUtf8));
    }

    #[test]
    fn skips_empty_lines() {
        let mut b = LineBuffer::new();
        b.push(b"\n\n{\"id\":1}\n\n");
        assert_eq!(b.next_line().unwrap().unwrap(), "{\"id\":1}");
    }
}
