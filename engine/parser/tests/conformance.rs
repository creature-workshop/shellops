//! Grammar-conformance corpus, kept under `test/fixtures/engine/conformance`.
//!
//! The corpus is the executable form of `planning/docs/grammar.md` and the
//! feature docs: it pins what the language accepts and rejects so the parser
//! cannot silently drift from the spec.
//!
//! - `valid/` — must parse.
//! - `invalid/` — must be rejected, with the expected error code encoded in
//!   the filename (`<name>.<CODE>.ops`, e.g. `env-untyped-entry.E003.ops`).
//! - `pending/` — legal per the spec but not yet implemented; must FAIL to
//!   parse today. When a tier lands and one of these starts parsing, this
//!   test fails to say: promote the fixture to `valid/`.

use std::fs;
use std::path::{Path, PathBuf};

fn conformance_dir(bucket: &str) -> PathBuf {
  Path::new(env!("CARGO_MANIFEST_DIR"))
    .join("../../test/fixtures/engine/conformance")
    .join(bucket)
}

fn fixtures(bucket: &str) -> Vec<PathBuf> {
  let dir = conformance_dir(bucket);
  let entries = fs::read_dir(&dir).unwrap_or_else(|err| panic!("read {}: {err}", dir.display()));

  let mut files: Vec<PathBuf> = entries
    .map(|entry| entry.expect("dir entry").path())
    .filter(|path| path.extension().is_some_and(|ext| ext == "ops"))
    .collect();
  files.sort();

  assert!(!files.is_empty(), "no fixtures in {}", dir.display());
  files
}

fn read_fixture(path: &Path) -> String {
  fs::read_to_string(path).unwrap_or_else(|err| panic!("read {}: {err}", path.display()))
}

/// The error code segment of an invalid fixture's name: `<name>.<CODE>.ops`.
fn expected_error_code(path: &Path) -> String {
  let stem = path
    .file_stem()
    .and_then(|stem| stem.to_str())
    .unwrap_or_default();
  let code = stem.rsplit('.').next().unwrap_or_default();

  assert!(
    code.starts_with('E') && code.len() == 4,
    "invalid fixture {} must be named <name>.<CODE>.ops",
    path.display()
  );
  code.to_string()
}

#[test]
fn valid_fixtures_parse() {
  for path in fixtures("valid") {
    let source = read_fixture(&path);
    if let Err(err) = parser::parse(&path, &source) {
      panic!(
        "expected {} to parse, got {} ({})",
        path.display(),
        err.code,
        err.key.as_str()
      );
    }
  }
}

#[test]
fn invalid_fixtures_reject_with_expected_code() {
  for path in fixtures("invalid") {
    let source = read_fixture(&path);
    let expected = expected_error_code(&path);

    match parser::parse(&path, &source) {
      Ok(_) => panic!("expected {} to be rejected", path.display()),
      Err(err) => assert_eq!(
        err.code.to_string(),
        expected,
        "wrong error code for {}",
        path.display()
      ),
    }
  }
}

#[test]
fn pending_fixtures_do_not_parse_yet() {
  for path in fixtures("pending") {
    let source = read_fixture(&path);
    if parser::parse(&path, &source).is_ok() {
      panic!(
        "{} now parses — promote it to conformance/valid",
        path.display()
      );
    }
  }
}
