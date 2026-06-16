//! The top-level IR document — the `role: "file"` root with its `$schema` and
//! `ir_version` markers, per `planning/docs/ir_schema.md`.

use crate::ir::Item;
use crate::{IR_VERSION, SCHEMA};
use serde::Serialize;

/// One lowered `.ops` file. The `payload` is a flat array of all IR items —
/// unit metadata, sources, imports, env, declarations, scripts, pipelines, and
/// the sourcemap — with no intermediate wrapper. Consumers query by `role`.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Document {
  #[serde(rename = "$schema")]
  pub schema: &'static str,
  pub ir_version: &'static str,
  pub role: &'static str,
  pub payload: Vec<Item>,
}

impl Document {
  pub fn new(payload: Vec<Item>) -> Self {
    Document {
      schema: SCHEMA,
      ir_version: IR_VERSION,
      role: "file",
      payload,
    }
  }

  /// Render the document as pretty-printed JSON.
  pub fn to_json(&self) -> String {
    serde_json::to_string_pretty(self).expect("IR document should serialize")
  }
}
