//! A typed view over the canonical `{ role, payload }` IR shape.
//!
//! The IR contract (see `planning/docs/ir_schema.md`) models every node as
//! `{ role, payload }` with an optional `name`. Payloads are either a scalar
//! leaf or a composite array of child nodes. Rather than invent a bespoke
//! struct per language feature, the resolver deserializes into [`IrNode`] and
//! queries it by role with the `find_one` / `find_all` combinators the schema
//! prescribes.

use serde::Deserialize;
use serde_json::Value;

/// One IR node in the canonical `{ role, payload }` shape.
///
/// `name` is the optional identity field for named nodes (pipelines, env
/// entries, sources, imports). `payload` is left as raw JSON so a node can be
/// a scalar leaf, a scalar array, or a composite array of child nodes — the
/// accessor methods discriminate per role.
#[derive(Debug, Clone, Deserialize)]
pub struct IrNode {
  pub role: String,

  #[serde(default)]
  pub name: Option<String>,

  #[serde(default)]
  pub payload: Value,
}

impl IrNode {
  /// The payload as a scalar string, if it is one.
  pub fn payload_str(&self) -> Option<&str> {
    self.payload.as_str()
  }

  /// The payload as a boolean, if it is one.
  pub fn payload_bool(&self) -> Option<bool> {
    self.payload.as_bool()
  }

  /// The payload interpreted as a composite array of child nodes.
  ///
  /// String shorthand (a bare `"qualified.op.name"`) is normalized to a single
  /// `call` node so consumers never special-case it, matching the schema's
  /// "consumers must normalize string shorthand to a call node" rule.
  pub fn children(&self) -> Vec<IrNode> {
    match &self.payload {
      Value::Array(items) => items.iter().filter_map(child_from_value).collect(),
      _ => Vec::new(),
    }
  }

  /// The single child with the given role, or `None`.
  pub fn find_one(&self, role: &str) -> Option<IrNode> {
    self.children().into_iter().find(|node| node.role == role)
  }

  /// Every child with the given role, in declaration order.
  pub fn find_all(&self, role: &str) -> Vec<IrNode> {
    self
      .children()
      .into_iter()
      .filter(|node| node.role == role)
      .collect()
  }

  /// Whether any child carries the given role (presence-only markers such as
  /// `entrypoint` and `block`).
  pub fn has_role(&self, role: &str) -> bool {
    self.children().iter().any(|node| node.role == role)
  }

  /// The scalar payload of the single child with the given role.
  pub fn child_str(&self, role: &str) -> Option<String> {
    self
      .find_one(role)
      .and_then(|node| node.payload_str().map(str::to_owned))
  }
}

/// Interpret one composite-array element as an [`IrNode`].
///
/// A bare string element is the schema's step shorthand for a no-arg call; it
/// is normalized into a `call` node whose sole child is the `target`.
fn child_from_value(value: &Value) -> Option<IrNode> {
  if let Some(target) = value.as_str() {
    return Some(call_from_shorthand(target));
  }

  IrNode::deserialize(value).ok()
}

/// Build a `call` node from a bare-string step shorthand.
fn call_from_shorthand(target: &str) -> IrNode {
  IrNode {
    role: "call".to_owned(),
    name: None,
    payload: Value::Array(vec![serde_json::json!({
      "role": "target",
      "payload": target,
    })]),
  }
}

/// The decoded top-level IR `file` unit.
///
/// The file's payload is a flat array of all IR items (sources, imports, env,
/// declarations, scripts, pipelines, sourcemap). Consumers query it by role.
#[derive(Debug, Clone)]
pub struct IrFile {
  root: IrNode,
}

impl IrFile {
  /// Parse a `file`-rooted IR document from JSON text.
  pub fn from_json(text: &str) -> Result<Self, serde_json::Error> {
    let root = serde_json::from_str::<IrNode>(text)?;
    Ok(Self { root })
  }

  /// Wrap an already-decoded `file` node.
  pub fn from_node(root: IrNode) -> Self {
    Self { root }
  }

  /// The flat array of top-level IR items.
  pub fn items(&self) -> Vec<IrNode> {
    self.root.children()
  }

  /// Every top-level item with the given role.
  pub fn items_with_role(&self, role: &str) -> Vec<IrNode> {
    self.root.find_all(role)
  }

  /// The single top-level item with the given role.
  pub fn item_with_role(&self, role: &str) -> Option<IrNode> {
    self.root.find_one(role)
  }

  /// The declared entrypoint pipeline name, if the file pins one.
  pub fn entrypoint(&self) -> Option<String> {
    self
      .item_with_role("entrypoint")
      .and_then(|node| node.payload_str().map(str::to_owned))
  }

  /// Every `pipeline` item, the executable center of the IR.
  pub fn pipelines(&self) -> Vec<IrNode> {
    self.items_with_role("pipeline")
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  fn node(json: serde_json::Value) -> IrNode {
    IrNode::deserialize(&json).expect("valid IR node")
  }

  #[test]
  fn find_one_and_find_all_filter_by_role() {
    let parent = node(serde_json::json!({
      "role": "pipeline",
      "payload": [
        { "role": "call", "payload": [{ "role": "target", "payload": "a" }] },
        { "role": "call", "payload": [{ "role": "target", "payload": "b" }] },
        { "role": "safety", "payload": "remote" }
      ]
    }));

    assert_eq!(parent.find_all("call").len(), 2);
    assert_eq!(
      parent
        .find_one("safety")
        .and_then(|n| n.payload_str().map(str::to_owned)),
      Some("remote".to_owned())
    );
  }

  #[test]
  fn string_shorthand_normalizes_to_call_node() {
    let parent = node(serde_json::json!({
      "role": "pipeline",
      "payload": ["bash.shellcheck"]
    }));

    let calls = parent.find_all("call");
    assert_eq!(calls.len(), 1);
    assert_eq!(
      calls[0].child_str("target"),
      Some("bash.shellcheck".to_owned())
    );
  }

  #[test]
  fn has_role_detects_presence_only_markers() {
    let pipeline = node(serde_json::json!({
      "role": "pipeline",
      "payload": [{ "role": "entrypoint" }]
    }));

    assert!(pipeline.has_role("entrypoint"));
    assert!(!pipeline.has_role("safety"));
  }
}
