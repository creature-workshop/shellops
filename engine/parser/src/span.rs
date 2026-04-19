use serde_json;
use serde_json::json;
use std::fmt::Display;
use std::path::PathBuf;

#[derive(Debug)]
pub struct Span {
  pub file: PathBuf,
  pub line: u32,
  pub column: u32,
}

impl Span {
  pub fn new(file: PathBuf, line: u32, column: u32) -> Self {
    Self { file, line, column }
  }

  pub fn to_string(&self) -> String {
    format!("{}:{}:{}", self.file.display(), self.line, self.column)
  }

  pub fn to_json(&self) -> serde_json::Value {
    json!({
      "file": self.file.to_string_lossy(),
      "line": self.line,
      "column": self.column,
    })
  }
}

impl Display for Span {
  fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> Result<(), std::fmt::Error> {
    write!(f, "{}:{}:{}", self.file.display(), self.line, self.column)
  }
}
