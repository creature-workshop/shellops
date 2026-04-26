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

  pub fn inc(self) -> Cursor {
    Cursor {
      byte_idx: self.byte_idx + 1,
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

  pub fn mut_inc(&mut self) {
    self.byte_idx += 1;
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
