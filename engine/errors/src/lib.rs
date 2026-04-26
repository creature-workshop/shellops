pub mod catalog;

use serde::{Deserialize, Serialize};
use std::fmt::{self, Display};
use std::path::Path;
use std::process::Command;
use thiserror::Error;

// ── Source location primitives ───────────────────────────────────────

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub struct Position {
  pub line: usize,
  pub column: usize,
}

impl Position {
  pub fn new(line: usize, column: usize) -> Self {
    Self { line, column }
  }
}

impl Display for Position {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    write!(f, "{}:{}", self.line, self.column)
  }
}

/// Generic span over a source file. The `File` parameter controls ownership:
/// borrowed (`&Path`) inside the engine where lifetimes tie errors to input,
/// owned (`String`) in `Diagnostic` where the span must be self-contained for
/// serialization.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub struct SourceSpan<File> {
  pub file: File,
  pub start: Position,
  pub end: Position,
}

/// Borrowed span used throughout the engine. Tied to the lifetime of the
/// source file so the parser and error types can reference it without copying.
pub type Span<'file> = SourceSpan<&'file Path>;

impl<File> SourceSpan<File> {
  pub fn new(file: File, start: Position, end: Position) -> Self {
    Self { file, start, end }
  }

  pub fn start(&self) -> Position {
    self.start
  }

  pub fn end(&self) -> Position {
    self.end
  }

  pub fn line_range(&self) -> (usize, usize) {
    (self.start.line, self.end.line)
  }
}

impl<'file> SourceSpan<&'file Path> {
  pub fn file(&self) -> &'file Path {
    self.file
  }
}

impl SourceSpan<String> {
  pub fn file(&self) -> &str {
    &self.file
  }
}

impl Display for SourceSpan<&Path> {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    write!(f, "{} {}->{}", self.file.display(), self.start, self.end)
  }
}

impl Display for SourceSpan<String> {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    write!(f, "{} {}->{}", self.file, self.start, self.end)
  }
}

// ── Error classification types ───────────────────────────────────────

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum Severity {
  Error,
  Warn,
}

impl Display for Severity {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    match self {
      Severity::Error => write!(f, "error"),
      Severity::Warn => write!(f, "warn"),
    }
  }
}

#[derive(Debug)]
enum ErrorSpace {
  Public,
  Internal,
}

impl ErrorSpace {
  pub fn from_prefix(prefix: char) -> Self {
    if prefix == 'e' {
      return ErrorSpace::Public;
    }

    ErrorSpace::Internal
  }

  pub fn to_prefix(&self) -> &'static str {
    match self {
      ErrorSpace::Public => "e",
      ErrorSpace::Internal => "E",
    }
  }
}

#[derive(Debug)]
pub struct ErrorCode {
  space: ErrorSpace,
  code: u16,
}

impl ErrorCode {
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

  #[allow(clippy::result_large_err)]
  pub fn from_string<'file>(raw: String, span: Span<'file>) -> Result<Self, OpXError<'file>> {
    let Some(prefix) = raw.chars().next() else {
      return Err(OpXError::invalid_error_code(raw, span));
    };

    if !matches!(prefix, 'e' | 'E') {
      return Err(OpXError::invalid_error_code(raw, span));
    }

    let Ok(code) = u16::from_str_radix(&raw[1..], 16) else {
      return Err(OpXError::invalid_error_code(raw, span));
    };

    let space = ErrorSpace::from_prefix(prefix);
    Ok(Self { space, code })
  }

  pub fn hex(code: u16) -> String {
    format!("{code:03X}")
  }

  pub fn catalog_key(&self) -> Option<&'static str> {
    catalog::get(&format!("catalog.{}.key", self))
  }

  pub fn catalog_help(&self) -> Option<&'static str> {
    catalog::get(&format!("catalog.{}.help", self))
  }

  pub fn catalog_message(&self, params: &[(&str, &str)]) -> String {
    let template = catalog::get(&format!("catalog.{}.message", self))
      .unwrap_or_else(|| panic!("missing catalog message for {self}"));
    catalog::format(template, params)
  }
}

impl Display for ErrorCode {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    write!(f, "{}{}", self.space.to_prefix(), Self::hex(self.code))
  }
}

impl Default for ErrorCode {
  fn default() -> Self {
    Self {
      space: ErrorSpace::Public,
      code: 0,
    }
  }
}

#[derive(Debug)]
pub enum ErrorOrigin {
  Syntax,
  Semantic,
  Type,
  Dependency,
  Emission,
  Environment,
  Operation,
  Pipeline,
  Unknown,
}

impl ErrorOrigin {
  pub fn as_str(&self) -> &'static str {
    match self {
      ErrorOrigin::Syntax => "syntax",
      ErrorOrigin::Semantic => "semantic",
      ErrorOrigin::Type => "type",
      ErrorOrigin::Dependency => "dependency",
      ErrorOrigin::Emission => "emission",
      ErrorOrigin::Environment => "environment",
      ErrorOrigin::Operation => "operation",
      ErrorOrigin::Pipeline => "pipeline",
      ErrorOrigin::Unknown => "unknown",
    }
  }
}

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct ErrorKey(String);

impl ErrorKey {
  const MAX_LEN: usize = 32;

  pub fn of(s: &str) -> Self {
    Self::validate(s).expect("invalid built-in error key");
    Self(s.to_owned())
  }

  #[allow(clippy::result_large_err)]
  pub fn new<'file>(s: &str, span: Span<'file>) -> Result<Self, OpXError<'file>> {
    Self::validate(s)
      .map(|_| Self(s.to_owned()))
      .map_err(|message| OpXError::invalid_error_key(message, span))
  }

  fn validate(s: &str) -> Result<(), &'static str> {
    if s.is_empty() {
      return Err(catalog::get("catalog.E001.reason.empty").expect("missing catalog entry"));
    }

    if s.len() > Self::MAX_LEN {
      return Err(catalog::get("catalog.E001.reason.too-long").expect("missing catalog entry"));
    }

    if !s.bytes().all(|b| b.is_ascii_lowercase() || b == b'-') {
      return Err(catalog::get("catalog.E001.reason.not-kebab").expect("missing catalog entry"));
    }

    if s.starts_with('-') || s.ends_with('-') {
      return Err(catalog::get("catalog.E001.reason.bad-hyphens").expect("missing catalog entry"));
    }

    Ok(())
  }

  pub fn as_str(&self) -> &str {
    &self.0
  }
}

impl Display for ErrorKey {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    write!(f, "{}", self.0)
  }
}

// ── Diagnostic (JSON wire format) ────────────────────────────────────

/// Flat, owned representation of an error used for JSON serialization.
///
/// `OpXError` borrows from the input source (`&'file Path`, `&'file str`)
/// and cannot implement `Deserialize`. `Diagnostic` owns all its data,
/// making it the stable contract between the engine, CLI `--json` output,
/// and any future external consumers.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Diagnostic {
  pub severity: Severity,
  pub code: String,
  pub key: String,
  pub message: String,

  #[serde(default, skip_serializing_if = "Option::is_none")]
  pub help: Option<String>,

  #[serde(default, skip_serializing_if = "Option::is_none")]
  pub origin: Option<String>,

  #[serde(default, skip_serializing_if = "Option::is_none")]
  pub location: Option<SourceSpan<String>>,

  #[serde(
    default = "null_json",
    skip_serializing_if = "serde_json::Value::is_null"
  )]
  pub context: serde_json::Value,

  #[serde(default, skip_serializing_if = "Vec::is_empty")]
  pub stack: Vec<String>,
}

fn null_json() -> serde_json::Value {
  serde_json::Value::Null
}

// ── OpXError ─────────────────────────────────────────────────────────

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
  pub source_text: Option<&'file str>,
}

impl<'file> OpXError<'file> {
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
      source_text: None,
    }
  }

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
      source_text: None,
    }
  }

  pub fn engine(code: ErrorCode, origin: ErrorOrigin, message: String, span: Span<'file>) -> Self {
    let key = ErrorKey::of(code.catalog_key().unwrap_or("unknown"));
    let help = code.catalog_help().unwrap_or("").to_string();
    Self {
      code,
      key,
      message,
      help,
      origin,
      context: serde_json::Value::Null,
      stack: Vec::new(),
      span,
      source_text: None,
    }
  }

  pub fn from_code(
    code: u16,
    origin: ErrorOrigin,
    params: &[(&str, &str)],
    span: Span<'file>,
  ) -> Self {
    let error_code = ErrorCode::internal(code);
    let message = error_code.catalog_message(params);
    Self::engine(error_code, origin, message, span)
  }

  pub fn invalid_error_key(reason: &str, span: Span<'file>) -> Self {
    Self::from_code(0x001, ErrorOrigin::Unknown, &[("reason", reason)], span)
  }

  pub fn invalid_error_code(raw: String, span: Span<'file>) -> Self {
    Self::from_code(0x002, ErrorOrigin::Unknown, &[("code", &raw)], span)
  }

  pub fn with_context(mut self, context: serde_json::Value) -> Self {
    self.context = context;
    self
  }

  pub fn with_source(mut self, source: &'file str) -> Self {
    self.source_text = Some(source);
    self
  }

  pub fn rethrow(mut self, location: String) -> Self {
    self.stack.push(location);
    self
  }

  pub fn to_diagnostic(&self) -> Diagnostic {
    Diagnostic {
      severity: Severity::Error,
      code: self.code.to_string(),
      key: self.key.as_str().to_string(),
      message: self.message.clone(),
      help: optional_help(&self.help),
      origin: Some(self.origin.as_str().to_string()),
      location: Some(SourceSpan::new(
        self.span.file().display().to_string(),
        self.span.start(),
        self.span.end(),
      )),
      context: self.context.clone(),
      stack: self.stack.clone(),
    }
  }
}

fn optional_help(help: &str) -> Option<String> {
  if help.is_empty() {
    return None;
  }

  Some(help.to_string())
}

impl Display for OpXError<'_> {
  fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
    let diagnostic = self.to_diagnostic();
    write!(
      f,
      "{}",
      render(
        &diagnostic,
        self.source_text,
        RenderOptions::auto_from_env()
      )
    )
  }
}

// ── Shell renderer bridge ────────────────────────────────────────────

struct RenderOptions {
  stream_is_terminal: bool,
}

impl RenderOptions {
  fn auto_from_env() -> Self {
    Self {
      stream_is_terminal: std::io::IsTerminal::is_terminal(&std::io::stderr()),
    }
  }

  #[cfg(test)]
  fn plain() -> Self {
    Self {
      stream_is_terminal: false,
    }
  }
}

fn render(diagnostic: &Diagnostic, source: Option<&str>, options: RenderOptions) -> String {
  match render_output(diagnostic, source, options) {
    Ok(output) => String::from_utf8_lossy(&output.stderr).into_owned(),
    Err(error) => fallback_render(diagnostic, error),
  }
}

fn render_output(
  diagnostic: &Diagnostic,
  source: Option<&str>,
  options: RenderOptions,
) -> std::io::Result<std::process::Output> {
  let mut command = renderer_command();
  apply_render_env(&mut command, options);
  append_diagnostic_args(&mut command, diagnostic);
  append_location_args(&mut command, diagnostic, source);
  command.output()
}

fn renderer_command() -> Command {
  let script = format!("{}\nopx_render_error \"$@\"", catalog::RENDERER_SH);
  let mut command = Command::new("sh");
  command.arg("-c").arg(&script).arg("ops-diag");
  command
}

fn apply_render_env(command: &mut Command, options: RenderOptions) {
  command.env("__OPS_ERROR_CATALOG_INLINE", catalog::CATALOG_TEXT);
  command.env(
    "OPS_RENDERER_STDERR_IS_TERMINAL",
    if options.stream_is_terminal {
      "1"
    } else {
      "0"
    },
  );
}

fn append_diagnostic_args(command: &mut Command, diagnostic: &Diagnostic) {
  command.args(["--code", &diagnostic.code]);
  command.args([
    "--severity",
    match &diagnostic.severity {
      Severity::Error => "error",
      Severity::Warn => "warn",
    },
  ]);
  command.args(["--message", &diagnostic.message]);
}

fn append_location_args(command: &mut Command, diagnostic: &Diagnostic, source: Option<&str>) {
  let Some(location) = &diagnostic.location else {
    return;
  };

  command.args(["--file", location.file()]);
  command.args(["--line", &location.start.line.to_string()]);
  command.args(["--col", &location.start.column.to_string()]);
  command.args(["--end-col", &location.end.column.to_string()]);

  let Some(lines) = source_lines_at_location(location, source) else {
    return;
  };

  if let Some(before) = lines.before {
    command.args(["--context-before", before]);
  }

  command.args(["--source", lines.error]);

  if let Some(after) = lines.after {
    command.args(["--context-after", after]);
  }
}

struct SourceLines<'source> {
  before: Option<&'source str>,
  error: &'source str,
  after: Option<&'source str>,
}

fn source_lines_at_location<'source>(
  location: &SourceSpan<String>,
  source: Option<&'source str>,
) -> Option<SourceLines<'source>> {
  let source = source?;
  let lines = source.split('\n').collect::<Vec<_>>();
  let index = location.start.line.saturating_sub(1);
  let error = lines.get(index)?;
  let before = index.checked_sub(1).and_then(|i| lines.get(i)).copied();
  let after = lines.get(index + 1).copied();

  Some(SourceLines {
    before,
    error,
    after,
  })
}

fn fallback_render(diagnostic: &Diagnostic, error: std::io::Error) -> String {
  format!(
    "{} {} ({}): {}\n",
    diagnostic.severity, diagnostic.key, diagnostic.code, error
  )
}

// ── Tests ────────────────────────────────────────────────────────────

#[cfg(test)]
mod tests {
  use super::*;

  fn diagnostic() -> Diagnostic {
    Diagnostic {
      severity: Severity::Error,
      code: "E001".to_string(),
      key: "unresolved-import".to_string(),
      message: "Cannot find module 'validaton'.".to_string(),
      help: Some("Did you mean './validation'?".to_string()),
      origin: Some("syntax".to_string()),
      location: Some(SourceSpan::new(
        "ci.ops".to_string(),
        Position::new(3, 6),
        Position::new(3, 17),
      )),
      context: serde_json::Value::Null,
      stack: Vec::new(),
    }
  }

  #[test]
  fn renders_via_shell_renderer() {
    let source = "@use std.log as log\n@use ./setup as setup\n@use ./validaton as validate\n";
    let rendered = render(&diagnostic(), Some(source), RenderOptions::plain());

    assert!(rendered.contains("error"));
    assert!(rendered.contains("E001"));
    assert!(rendered.contains("Cannot find module 'validaton'."));
    assert!(rendered.contains("./validaton"));
  }

  #[test]
  fn renders_without_source() {
    let rendered = render(&diagnostic(), None, RenderOptions::plain());

    assert!(rendered.contains("error"));
    assert!(rendered.contains("E001"));
    assert!(rendered.contains("Cannot find module 'validaton'."));
  }

  #[test]
  fn catalog_lookup_returns_known_key() {
    assert_eq!(catalog::get("catalog.E003.key"), Some("unexpected-token"));
  }

  #[test]
  fn catalog_lookup_returns_none_for_unknown() {
    assert_eq!(catalog::get("catalog.ZZZZ.key"), None);
  }

  #[test]
  fn severity_displays_correctly() {
    assert_eq!(format!("{}", Severity::Error), "error");
    assert_eq!(format!("{}", Severity::Warn), "warn");
  }

  fn test_span() -> Span<'static> {
    SourceSpan::new(
      Path::new("test.ops"),
      Position::new(1, 1),
      Position::new(1, 1),
    )
  }

  #[test]
  fn valid_error_key() {
    assert!(ErrorKey::new("unresolved-import", test_span()).is_ok());
  }

  #[test]
  fn error_key_displays_inner_key() {
    assert_eq!(
      format!("{}", ErrorKey::of("unresolved-import")),
      "unresolved-import"
    );
  }

  #[test]
  fn error_key_rejects_mixed_case() {
    assert!(ErrorKey::new("Upper-Case", test_span()).is_err());
  }

  #[test]
  fn error_key_rejects_leading_hyphen() {
    assert!(ErrorKey::new("-bad", test_span()).is_err());
  }

  #[test]
  fn error_key_rejects_trailing_hyphen() {
    assert!(ErrorKey::new("bad-", test_span()).is_err());
  }

  #[test]
  fn error_key_rejects_too_long() {
    assert!(
      ErrorKey::new(
        "this-key-seems-okay-but-is-in-fact-far-to-long-to-actually-be-valid",
        test_span()
      )
      .is_err()
    );
  }

  #[test]
  fn error_key_rejects_snake_case() {
    assert!(ErrorKey::new("this_aint_python", test_span()).is_err())
  }

  #[test]
  fn error_key_rejects_non_alpha() {
    let arr = [
      "~", "!", "@", "#", "$", "%", "^", "&", "*", "(", ")", "+", "=", "|", "\\", "'", "\"", "[",
      "]", "{", "}", ";", ":", ".", ",", "/", "?", "<", ">", " ", "`", "\t", "\n", "\r", "🤔",
    ];

    for c in arr {
      assert!(ErrorKey::new(c, test_span()).is_err());
    }
  }

  #[test]
  fn error_key_rejects_empty() {
    assert!(ErrorKey::new("", test_span()).is_err());
  }

  #[test]
  fn error_key_rejects_numbers() {
    let arr = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"];

    for c in arr {
      assert!(ErrorKey::new(c, test_span()).is_err());
    }
  }

  #[test]
  fn error_code_parses_public_code() {
    let code = ErrorCode::from_string("e001".to_string(), test_span()).unwrap();

    assert_eq!(code.to_string(), "e001");
  }

  #[test]
  fn error_code_rejects_invalid_code() {
    assert!(ErrorCode::from_string("oops".to_string(), test_span()).is_err());
  }

  #[test]
  fn error_code_formats_base_ten_as_hex() {
    assert_eq!(ErrorCode::hex(12), "00C");
  }

  #[test]
  fn position_and_span_display_locations() {
    let span = SourceSpan::new(
      Path::new("nested/test.ops"),
      Position::new(2, 3),
      Position::new(2, 9),
    );
    let owned_span = SourceSpan::new(
      "nested/test.ops".to_string(),
      Position::new(2, 3),
      Position::new(2, 9),
    );

    assert_eq!(format!("{}", Position::new(2, 3)), "2:3");
    assert_eq!(format!("{span}"), "nested/test.ops 2:3->2:9");
    assert_eq!(format!("{owned_span}"), "nested/test.ops 2:3->2:9");
    assert_eq!(span.file(), Path::new("nested/test.ops"));
    assert_eq!(owned_span.file(), "nested/test.ops");
    assert_eq!(span.line_range(), (2, 2));
  }

  #[test]
  fn error_origin_names_cover_all_variants() {
    let origins = [
      (ErrorOrigin::Syntax, "syntax"),
      (ErrorOrigin::Semantic, "semantic"),
      (ErrorOrigin::Type, "type"),
      (ErrorOrigin::Dependency, "dependency"),
      (ErrorOrigin::Emission, "emission"),
      (ErrorOrigin::Environment, "environment"),
      (ErrorOrigin::Operation, "operation"),
      (ErrorOrigin::Pipeline, "pipeline"),
      (ErrorOrigin::Unknown, "unknown"),
    ];

    for (origin, name) in origins {
      assert_eq!(origin.as_str(), name);
    }
  }

  #[test]
  fn error_code_parses_internal_code() {
    let code = ErrorCode::from_string("E00F".to_string(), test_span()).unwrap();

    assert_eq!(code.to_string(), "E00F");
  }

  #[test]
  fn error_code_rejects_empty_and_non_hex_codes() {
    assert!(ErrorCode::from_string("".to_string(), test_span()).is_err());
    assert!(ErrorCode::from_string("eZZZ".to_string(), test_span()).is_err());
  }

  #[test]
  fn error_code_reads_catalog_fields_and_formats_message() {
    let code = ErrorCode::internal(0x003);

    assert_eq!(code.catalog_key(), Some("unexpected-token"));
    assert_eq!(
      code.catalog_message(&[("expected", "Identifier"), ("got", "EOF")]),
      "expected Identifier, got EOF"
    );
    assert!(
      code
        .catalog_help()
        .expect("catalog help should exist")
        .contains("expected statement forms")
    );
  }

  #[test]
  fn simple_error_converts_to_minimal_diagnostic() {
    let error = OpXError::simple(
      ErrorKey::of("missing-step"),
      "missing step".to_string(),
      test_span(),
    );
    let diagnostic = error.to_diagnostic();

    assert_eq!(diagnostic.severity, Severity::Error);
    assert_eq!(diagnostic.code, "e000");
    assert_eq!(diagnostic.key, "missing-step");
    assert_eq!(diagnostic.message, "missing step");
    assert_eq!(diagnostic.origin, Some("pipeline".to_string()));
    assert_eq!(diagnostic.help, None);
    assert_eq!(diagnostic.context, serde_json::Value::Null);
    assert!(diagnostic.stack.is_empty());
  }

  #[test]
  fn structured_error_preserves_context_help_and_stack() {
    let error = OpXError::structured(
      ErrorKey::of("bad-config"),
      "bad config".to_string(),
      "check config".to_string(),
      Some(0x00C),
      serde_json::json!({ "field": "path" }),
      test_span(),
    )
    .with_context(serde_json::json!({ "field": "name" }))
    .rethrow("loader".to_string());
    let diagnostic = error.to_diagnostic();

    assert_eq!(diagnostic.code, "e00C");
    assert_eq!(diagnostic.help, Some("check config".to_string()));
    assert_eq!(diagnostic.context, serde_json::json!({ "field": "name" }));
    assert_eq!(diagnostic.stack, vec!["loader".to_string()]);
  }

  #[test]
  fn diagnostic_deserialize_defaults_context_and_stack() {
    let diagnostic: Diagnostic = serde_json::from_value(serde_json::json!({
      "severity": "error",
      "code": "E001",
      "key": "invalid-error-key",
      "message": "bad key"
    }))
    .expect("diagnostic should deserialize");

    assert_eq!(diagnostic.context, serde_json::Value::Null);
    assert!(diagnostic.stack.is_empty());
    assert!(diagnostic.location.is_none());
  }

  #[test]
  fn source_lines_handles_missing_source_and_out_of_range_locations() {
    let location = SourceSpan::new(
      "test.ops".to_string(),
      Position::new(4, 1),
      Position::new(4, 5),
    );

    assert!(source_lines_at_location(&location, None).is_none());
    assert!(source_lines_at_location(&location, Some("one\ntwo")).is_none());
  }

  #[test]
  fn source_lines_extracts_context_around_location() {
    let location = SourceSpan::new(
      "test.ops".to_string(),
      Position::new(2, 1),
      Position::new(2, 5),
    );
    let lines = source_lines_at_location(&location, Some("before\nerror\nafter"))
      .expect("source lines should be present");

    assert_eq!(lines.before, Some("before"));
    assert_eq!(lines.error, "error");
    assert_eq!(lines.after, Some("after"));
  }

  #[test]
  fn fallback_render_includes_error_summary() {
    let rendered = fallback_render(&diagnostic(), std::io::Error::other("renderer missing"));

    assert!(rendered.contains("error unresolved-import (E001): renderer missing"));
  }
}
