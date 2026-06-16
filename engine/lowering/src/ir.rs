//! The logical IR model: a tree of `{ role, payload }` nodes with optional
//! `name`, per `planning/docs/ir_schema.md`.
//!
//! Two payload rules from the schema:
//!
//! 1. **Leaf payload** — a scalar (string, number, boolean) or an array of
//!    scalars. Serializes directly.
//! 2. **Composite payload** — an array of `{ role, payload }` items.
//!
//! A third, degenerate form is a **marker** — a role-only node with no payload
//! at all (e.g. `{ "role": "entrypoint" }`). The schema also permits a bare
//! scalar item inside a composite array (the "string shorthand" for an argless
//! call), so a composite item is either a nested [`Node`] or a bare [`Scalar`].

use serde::Serialize;

/// One IR node. Only `role`, the optional `name`, and the optional `payload`
/// live at the top level; everything else is carried inside the payload.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Node {
  pub role: &'static str,
  #[serde(skip_serializing_if = "Option::is_none")]
  pub name: Option<String>,
  #[serde(skip_serializing_if = "Option::is_none")]
  pub payload: Option<Payload>,
}

/// A node payload: a scalar leaf, an array of scalar leaves, or a composite
/// array of items.
#[derive(Debug, Clone, PartialEq, Serialize)]
#[serde(untagged)]
pub enum Payload {
  /// A single scalar leaf (`string`, `int`, `number`, `bool`).
  Leaf(Scalar),
  /// An array of scalar leaves (e.g. an env `default` list).
  Scalars(Vec<Scalar>),
  /// A composite array of `{ role, payload }` items.
  Items(Vec<Item>),
}

/// A composite-array element: a nested node, or a bare scalar (the call
/// string-shorthand).
#[derive(Debug, Clone, PartialEq, Serialize)]
#[serde(untagged)]
pub enum Item {
  Node(Node),
  Scalar(Scalar),
}

/// A typed scalar value, matching the serialization-format scalar types.
#[derive(Debug, Clone, PartialEq, Serialize)]
#[serde(untagged)]
pub enum Scalar {
  String(String),
  Int(i64),
  Bool(bool),
}

impl Node {
  /// A composite node with no `name`.
  pub fn composite(role: &'static str, items: Vec<Item>) -> Self {
    Node {
      role,
      name: None,
      payload: Some(Payload::Items(items)),
    }
  }

  /// A composite node with a `name`.
  pub fn named(role: &'static str, name: impl Into<String>, items: Vec<Item>) -> Self {
    Node {
      role,
      name: Some(name.into()),
      payload: Some(Payload::Items(items)),
    }
  }

  /// A leaf node carrying a single string scalar.
  pub fn string(role: &'static str, value: impl Into<String>) -> Self {
    Node {
      role,
      name: None,
      payload: Some(Payload::Leaf(Scalar::String(value.into()))),
    }
  }

  /// A leaf node carrying a single boolean scalar.
  pub fn bool(role: &'static str, value: bool) -> Self {
    Node {
      role,
      name: None,
      payload: Some(Payload::Leaf(Scalar::Bool(value))),
    }
  }

  /// A leaf node carrying a named-payload string scalar (the schema's
  /// `{ role, name, payload }` leaf form, e.g. an `import` node).
  pub fn named_string(
    role: &'static str,
    name: impl Into<String>,
    value: impl Into<String>,
  ) -> Self {
    Node {
      role,
      name: Some(name.into()),
      payload: Some(Payload::Leaf(Scalar::String(value.into()))),
    }
  }

  /// A leaf node carrying an array of scalars (e.g. an env `default` list or a
  /// span `[line, column, byte]` tuple).
  pub fn scalars(role: &'static str, values: Vec<Scalar>) -> Self {
    Node {
      role,
      name: None,
      payload: Some(Payload::Scalars(values)),
    }
  }

  /// A marker node: a role-only node with no payload at all (e.g.
  /// `entrypoint`, `block`).
  pub fn marker(role: &'static str) -> Self {
    Node {
      role,
      name: None,
      payload: None,
    }
  }

  /// Wrap this node as a composite-array item.
  pub fn into_item(self) -> Item {
    Item::Node(self)
  }
}
