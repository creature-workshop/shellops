pub use errors::{Position, Span};
use std::path::Path;

#[derive(Debug, Clone)]
pub struct SourceFile<'file> {
  path: &'file Path,
  source: &'file str,
  cursor: Cursor,
}

impl<'file> SourceFile<'file> {
  pub fn new(path: &'file Path, source: &'file str) -> Self {
    Self {
      path,
      source,
      cursor: Cursor::new(),
    }
  }

  pub fn path(&self) -> &'file Path {
    self.path
  }

  pub fn source(&self) -> &'file str {
    self.source
  }

  pub fn cursor(&self) -> &Cursor {
    &self.cursor
  }

  pub fn with_cursor<F, R>(&mut self, f: F) -> R
  where
    F: FnOnce(Cursor, &'file str, &'file Path) -> (R, Cursor),
  {
    let (result, cursor) = f(self.cursor, self.source, self.path);
    self.cursor = cursor;
    result
  }
}

/// File Cursor

#[derive(Debug, Clone, Copy)]
pub struct Cursor {
  byte_idx: usize,
  line: usize,
  column: usize,
}

impl Cursor {
  pub fn new() -> Self {
    Self {
      byte_idx: 0,
      line: 1,
      column: 1,
    }
  }

  pub fn peek(&self, n: usize) -> (usize, usize) {
    (self.byte_idx, self.byte_idx + n)
  }

  pub fn pop(self, n: usize) -> ((usize, usize), Cursor) {
    ((self.byte_idx, self.byte_idx + n), self.jump(n))
  }

  pub fn here(&self) -> usize {
    self.byte_idx
  }

  pub fn nl(self) -> Cursor {
    Cursor {
      line: self.line + 1,
      column: 1,
      ..self
    }
  }

  pub fn mut_nl(&mut self) {
    self.column = 1;
    self.line += 1;
  }

  pub fn inc(self, c: char) -> Cursor {
    Cursor {
      byte_idx: self.byte_idx + c.len_utf8(),
      column: self.column + 1,
      ..self
    }
  }

  pub fn inc_nl(self) -> Cursor {
    Cursor {
      byte_idx: self.byte_idx + 1,
      line: self.line + 1,
      column: 1,
    }
  }

  pub fn mut_inc(&mut self, c: char) {
    self.byte_idx += c.len_utf8();
    self.column += 1;
  }

  pub fn jump(self, n: usize) -> Cursor {
    Cursor {
      byte_idx: self.byte_idx + n,
      column: self.column + n,
      ..self
    }
  }

  pub fn mut_jump(&mut self, n: usize) {
    self.byte_idx += n;
    self.column += n;
  }

  pub fn pos(&self) -> Position {
    Position::new(self.line, self.column)
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn source_file_exposes_path_source_and_cursor() {
    let path = Path::new("test.ops");
    let file = SourceFile::new(path, "@release {}");

    assert_eq!(file.path(), path);
    assert_eq!(file.source(), "@release {}");
    assert_eq!(file.cursor().here(), 0);
    assert_eq!(file.cursor().pos(), Position::new(1, 1));
  }

  #[test]
  fn source_file_with_cursor_updates_position() {
    let path = Path::new("test.ops");
    let mut file = SourceFile::new(path, "abc");
    let text = file.with_cursor(|cursor, source, file| {
      let ((start, end), cursor) = cursor.pop(2);
      ((&source[start..end], file.display().to_string()), cursor)
    });

    assert_eq!(text, ("ab", "test.ops".to_string()));
    assert_eq!(file.cursor().here(), 2);
    assert_eq!(file.cursor().pos(), Position::new(1, 3));
  }

  #[test]
  fn cursor_immutable_moves_return_new_positions() {
    let cursor = Cursor::new();
    let jumped = cursor.jump(3);
    let newline = jumped.nl();
    let incremented = newline.inc('a');
    let next_line = incremented.inc_nl();

    assert_eq!(cursor.here(), 0);
    assert_eq!(jumped.pos(), Position::new(1, 4));
    assert_eq!(newline.pos(), Position::new(2, 1));
    assert_eq!(incremented.pos(), Position::new(2, 2));
    assert_eq!(next_line.pos(), Position::new(3, 1));
  }

  #[test]
  fn cursor_inc_moves_by_utf8_width() {
    let cursor = Cursor::new().inc('�');

    assert_eq!(cursor.here(), 3);
    assert_eq!(cursor.pos(), Position::new(1, 2));
  }

  #[test]
  fn cursor_mutating_moves_update_in_place() {
    let mut cursor = Cursor::new();

    cursor.mut_jump(2);
    cursor.mut_inc('a');
    cursor.mut_nl();

    assert_eq!(cursor.here(), 3);
    assert_eq!(cursor.pos(), Position::new(2, 1));
  }
}
