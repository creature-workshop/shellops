//! The resolved env surface.
//!
//! The env surface is the set of typed inputs a pipeline accepts. It comes
//! from the file-level `env` block (declaration env) merged with op-level env
//! contributed by consumed registry ops. When two sources define the same key
//! with conflicting type or default, the author must disambiguate in
//! `env = {}` — the resolver reports that as an error rather than silently
//! picking a winner.
//!
//! The basic-registry slice carries no op-level env, so today the surface is
//! the declaration env; the merge + conflict machinery is in place for when
//! op-level env lands.

use crate::error;
use crate::ir::{IrFile, IrNode};
use errors::Diagnostic;
use serde::Serialize;

/// One typed env entry on the resolved surface.
#[derive(Debug, Clone, Serialize)]
pub struct EnvEntry {
  pub name: String,
  /// The scalar type name (`string`, `secret`, ...) or the list element type.
  pub ty: String,
  /// Whether the entry is a list type.
  pub list: bool,
  /// Whether the value is required (no default and `required: true`).
  pub required: bool,
  /// Whether the entry carries a `@secret` type.
  pub secret: bool,
  /// Whether the entry declares a default value.
  pub has_default: bool,
  /// Where the entry came from: `declaration` or a consumed op name.
  pub source: String,
}

/// The merged env surface for a file.
#[derive(Debug, Clone, Default, Serialize)]
pub struct EnvSurface {
  pub entries: Vec<EnvEntry>,
}

/// Build the env surface from the file's declaration `env` block.
///
/// Conflicting keys across sources are reported; the first definition wins so
/// the surface stays usable for downstream dumping.
pub fn build(file: &IrFile) -> (EnvSurface, Vec<Diagnostic>) {
  let mut diagnostics = Vec::new();
  let mut surface = EnvSurface::default();

  let Some(env_block) = file.item_with_role("env") else {
    return (surface, diagnostics);
  };

  for entry_node in env_block.find_all("entry") {
    let Some(entry) = env_entry_from_node(&entry_node) else {
      continue;
    };
    merge_entry(&mut surface, entry, &mut diagnostics);
  }

  (surface, diagnostics)
}

/// Decode one `entry` IR node into an [`EnvEntry`].
///
/// The `type` payload is either a scalar string (`"string"`, `"secret"`) or a
/// composite carrying `name` / `list` / `separator` children for list types.
fn env_entry_from_node(entry: &IrNode) -> Option<EnvEntry> {
  let name = entry.name.clone()?;
  let (ty, list) = entry_type(entry);
  let secret = ty == "secret";
  let required = entry
    .find_one("required")
    .and_then(|node| node.payload_bool())
    .unwrap_or(false);
  let has_default = entry.find_one("default").is_some();

  Some(EnvEntry {
    name,
    ty,
    list,
    required: required && !has_default,
    secret,
    has_default,
    source: "declaration".to_owned(),
  })
}

/// Resolve an entry's `(type, is_list)` from its scalar or composite `type`.
fn entry_type(entry: &IrNode) -> (String, bool) {
  let Some(type_node) = entry.find_one("type") else {
    return (String::new(), false);
  };

  if let Some(scalar) = type_node.payload_str() {
    return (scalar.to_owned(), false);
  }

  let name = type_node.child_str("name").unwrap_or_default();
  let list = type_node
    .find_one("list")
    .and_then(|node| node.payload_bool())
    .unwrap_or(false);
  (name, list)
}

/// Insert an entry, reporting a conflict when a clashing key already exists.
///
/// A conflict is a same-name key whose type or default disagrees with the
/// existing entry; identical re-declarations are idempotent and ignored.
fn merge_entry(surface: &mut EnvSurface, entry: EnvEntry, diagnostics: &mut Vec<Diagnostic>) {
  let Some(existing) = surface.entries.iter().find(|e| e.name == entry.name) else {
    surface.entries.push(entry);
    return;
  };

  if conflicts(existing, &entry) {
    let sources = vec![existing.source.clone(), entry.source.clone()];
    diagnostics.push(error::env_key_conflict(&entry.name, &sources));
  }
}

/// Whether two same-named entries disagree on type, list-ness, or default.
fn conflicts(a: &EnvEntry, b: &EnvEntry) -> bool {
  a.ty != b.ty || a.list != b.list || a.has_default != b.has_default
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::ir::{IrFile, IrNode};

  fn file(json: serde_json::Value) -> IrFile {
    IrFile::from_node(IrNode {
      role: "file".to_owned(),
      name: None,
      payload: json,
    })
  }

  #[test]
  fn reads_scalar_and_list_entries() {
    let ir = file(serde_json::json!([{
      "role": "env",
      "payload": [
        {
          "role": "entry",
          "name": "DEPLOY_TARGET",
          "payload": [
            { "role": "type", "payload": "string" },
            { "role": "required", "payload": true }
          ]
        },
        {
          "role": "entry",
          "name": "TARGETS",
          "payload": [
            { "role": "type", "payload": [
              { "role": "name", "payload": "string" },
              { "role": "list", "payload": true }
            ]},
            { "role": "default", "payload": ["linux"] }
          ]
        }
      ]
    }]));

    let (surface, diagnostics) = build(&ir);

    assert!(diagnostics.is_empty());
    let target = &surface.entries[0];
    assert_eq!(target.ty, "string");
    assert!(target.required);

    let targets = &surface.entries[1];
    assert!(targets.list);
    assert!(targets.has_default);
    assert!(!targets.required);
  }

  #[test]
  fn secret_entries_are_flagged() {
    let ir = file(serde_json::json!([{
      "role": "env",
      "payload": [{
        "role": "entry",
        "name": "TOKEN",
        "payload": [{ "role": "type", "payload": "secret" }]
      }]
    }]));

    let (surface, _) = build(&ir);
    assert!(surface.entries[0].secret);
  }

  #[test]
  fn conflicting_redeclaration_is_reported() {
    let ir = file(serde_json::json!([{
      "role": "env",
      "payload": [
        {
          "role": "entry",
          "name": "DUP",
          "payload": [{ "role": "type", "payload": "string" }]
        },
        {
          "role": "entry",
          "name": "DUP",
          "payload": [{ "role": "type", "payload": "int" }]
        }
      ]
    }]));

    let (_, diagnostics) = build(&ir);
    assert!(diagnostics.iter().any(|d| d.key == "env-key-conflict"));
  }
}
