use crate::file::Span;
use serde_json;
use serde_json::json;
use std::fmt::Display;
use thiserror::Error;

#[derive(Debug, Error)]
pub struct OpXError<'file> {
  pub code: ErrorCode,
  pub key: ErrorKey,
  pub message: String,
  pub help: String,
  pub origin: ErrorOrigin,
  pub context: serde_json::Value,
  pub stack: Vec<String>,
  pub span: Span<'file>,
}

impl<'file> OpXError<'file> {
  /// Simple user throw: `throw key "message"`
  /// Code defaults to e000, origin is always Custom.
  pub fn simple(key: ErrorKey, message: String, span: Span<'file>) -> Self {
    Self {
      code: ErrorCode::default(),
      key,
      message,
      help: String::new(),
      origin: ErrorOrigin::Pipeline,
      context: serde_json::Value::Null,
      stack: Vec::new(),
      span,
    }
  }

  /// Structured user throw: `throw @error { key, message, help, ... }`
  /// Code is optional (defaults to e000), help is required.
  pub fn structured(
    key: ErrorKey,
    message: String,
    help: String,
    code: Option<u16>,
    context: serde_json::Value,
    span: Span<'file>,
  ) -> Self {
    Self {
      code: code.map_or(ErrorCode::default(), ErrorCode::public),
      key,
      message,
      help,
      origin: ErrorOrigin::Pipeline,
      context,
      stack: Vec::new(),
      span,
    }
  }

  /// Engine-emitted error from the compiler catalog.
  pub fn engine(
    code: ErrorCode,
    key: ErrorKey,
    origin: ErrorOrigin,
    message: String,
    help: String,
    span: Span<'file>,
  ) -> Self {
    Self {
      code,
      key,
      message,
      help,
      origin,
      context: serde_json::Value::Null,
      stack: Vec::new(),
      span,
    }
  }

  pub fn with_context(mut self, context: serde_json::Value) -> Self {
    self.context = context;
    self
  }

  /// Rethrow: preserves the original error, appends current location to stack.
  pub fn rethrow(mut self, location: String) -> Self {
    self.stack.push(location);
    self
  }
}

#[derive(Debug)]
enum ErrorSpace {
  Public,
  Internal,
}

#[derive(Debug)]
pub struct ErrorCode {
  space: ErrorSpace,
  code: u16,
}

#[derive(Debug)]
pub enum ErrorOrigin {
  /// Syntax error, found during AST parsing
  Syntax,

  /// Semantic error, found during AST validation
  Semantic,

  /// Type error, found during IR validation
  Type,

  /// Runtime error, found during dependency sorting
  Dependency,

  /// Emission error, found during POSIX code generation
  Emission,

  /// Environment error, found during environment validation
  Environment,

  /// Runtime error when executing individual operations
  Operation,

  /// Runtime error, found during runtime execution
  Pipeline,

  /// Unknown error
  Unknown,
}

impl ErrorSpace {
  pub fn from_prefix(prefix: char) -> Self {
    if prefix == 'e' {
      ErrorSpace::Public
    } else {
      ErrorSpace::Internal
    }
  }

  pub fn to_prefix(&self) -> String {
    match self {
      ErrorSpace::Public => String::from("e"),
      ErrorSpace::Internal => String::from("E"),
    }
  }

  pub fn to_string(&self) -> String {
    match self {
      ErrorSpace::Public => String::from("public"),
      ErrorSpace::Internal => String::from("internal"),
    }
  }
}

impl ErrorCode {
  pub fn default() -> Self {
    Self {
      space: ErrorSpace::Public,
      code: 0,
    }
  }

  pub fn public(code: u16) -> Self {
    Self {
      space: ErrorSpace::Public,
      code,
    }
  }

  pub fn internal(code: u16) -> Self {
    Self {
      space: ErrorSpace::Internal,
      code,
    }
  }

  pub fn from_string(code: String) -> Self {
    let prefix = code.chars().next().unwrap();
    let code = code[1..].parse::<u16>().unwrap();
    let space = ErrorSpace::from_prefix(prefix);
    Self { space, code }
  }

  pub fn to_string(&self) -> String {
    format!("{}{:03X}", self.space.to_prefix(), self.code)
  }

  pub fn to_json(&self) -> serde_json::Value {
    json!({
      "space": self.space.to_string(),
      "code": self.code,
    })
  }
}

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct ErrorKey(String);

impl ErrorKey {
  const MAX_LEN: usize = 32;

  pub fn new(s: &str) -> Result<Self, &'static str> {
    if s.is_empty() {
      return Err("error key cannot be empty");
    }

    if s.len() > Self::MAX_LEN {
      return Err("error key must be 32 characters or less");
    }

    if !s.bytes().all(|b| b.is_ascii_lowercase() || b == b'-') {
      return Err("error key must be kebab-case (lowercase ascii, digits, hyphens)");
    }

    if s.starts_with('-') || s.ends_with('-') {
      return Err("error key must not start or end with a hyphen");
    }

    Ok(Self(s.to_owned()))
  }

  pub fn as_str(&self) -> &str {
    &self.0
  }
}

impl Display for ErrorKey {
  fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> Result<(), std::fmt::Error> {
    write!(f, "{}", self.0)
  }
}

impl Display for OpXError<'_> {
  fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> Result<(), std::fmt::Error> {
    write!(f, "error[{}]: {}", self.code.to_string(), self.key)
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn valid_error_key() {
    assert!(ErrorKey::new("unresolved-import").is_ok());
  }

  #[test]
  fn error_key_rejects_mixed_case() {
    assert!(ErrorKey::new("Upper-Case").is_err());
  }

  #[test]
  fn error_key_rejects_leading_hyphen() {
    assert!(ErrorKey::new("-bad").is_err());
  }

  #[test]
  fn error_key_rejects_trailing_hyphen() {
    assert!(ErrorKey::new("bad-").is_err());
  }

  #[test]
  fn error_key_rejects_too_long() {
    assert!(
      ErrorKey::new("this-key-seems-okay-but-is-in-fact-far-to-long-to-actually-be-valid").is_err()
    );
  }

  #[test]
  fn error_key_rejects_snake_case() {
    assert!(ErrorKey::new("this_aint_python").is_err())
  }

  #[test]
  fn error_key_rejects_non_alpha() {
    let arr = [
      "~", "!", "@", "#", "$", "%", "^", "&", "*", "(", ")", "+", "=", "|", "\\", "'", "\"", "[",
      "]", "{", "}", ";", ":", ".", ",", "/", "?", "<", ">", " ", "`", "\t", "\n", "\r", "🤔",
    ];

    for c in arr {
      assert!(ErrorKey::new(c).is_err());
    }
  }

  #[test]
  fn error_key_rejects_empty() {
    assert!(ErrorKey::new("").is_err());
  }

  #[test]
  fn error_key_rejects_numbers() {
    let arr = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"];

    for c in arr {
      assert!(ErrorKey::new(c).is_err());
    }
  }
}
