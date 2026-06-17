//! A typed view over the op registry JSON.
//!
//! The registry document (see `planning/docs/registry.md`) carries ops,
//! primitives, types, and per-op parameter and contract metadata. The resolver
//! reads it to validate call targets and surface op-level safety flags. This
//! view models only the `ops`/`primitives` slice those passes need today, and
//! silently ignores the remaining fields the document reserves for later tiers.

use serde::Deserialize;
use std::collections::BTreeMap;

/// The decoded registry document.
#[derive(Debug, Clone, Default, Deserialize)]
pub struct Registry {
  #[serde(default)]
  pub ops: BTreeMap<String, Op>,

  #[serde(default)]
  pub primitives: Vec<String>,
}

/// One registered operation.
#[derive(Debug, Clone, Default, Deserialize)]
pub struct Op {
  /// `remote` / `dangerous` / `deprecated` safety flags carried by the op.
  /// Transitive safety folds these into the pipelines that call the op.
  #[serde(default)]
  pub safety: Vec<String>,

  #[serde(default)]
  pub infix: bool,
}

impl Registry {
  /// Parse a registry document from JSON text.
  pub fn from_json(text: &str) -> Result<Self, serde_json::Error> {
    serde_json::from_str(text)
  }

  /// Look up a registered op by its qualified name.
  pub fn op(&self, name: &str) -> Option<&Op> {
    self.ops.get(name)
  }

  /// Whether a qualified op name is registered.
  pub fn has_op(&self, name: &str) -> bool {
    self.ops.contains_key(name)
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  const BASIC: &str = include_str!("../../../test/fixtures/engine/registry.basic.json");

  #[test]
  fn parses_basic_fixture() {
    let registry = Registry::from_json(BASIC).expect("registry parses");

    assert!(registry.has_op("git.current-branch"));
    assert!(registry.has_op("log.info"));
    assert!(registry.op("condition.eq").expect("eq present").infix);
    assert!(registry.primitives.contains(&"string".to_owned()));
  }

  #[test]
  fn unknown_op_is_absent() {
    let registry = Registry::from_json(BASIC).expect("registry parses");
    assert!(!registry.has_op("does.not-exist"));
  }

  #[test]
  fn op_safety_flags_default_empty() {
    let registry = Registry::from_json(BASIC).expect("registry parses");
    assert!(registry.op("log.info").expect("present").safety.is_empty());
  }
}
