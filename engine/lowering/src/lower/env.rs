//! Lowering of the `env = { ... }` block and its entries.

use crate::ir::Node;
use ast::{EnvBlock, EnvEntry, Expr, ExprKind, File, TopLevel};

use super::Lowerer;
use super::helpers::expr_debug_text;

impl Lowerer {
  /// Lower the (at most one) `env = { ... }` block to an `env` node.
  pub(super) fn lower_env(&mut self, file: &File) -> Option<Node> {
    let block = file.items.iter().find_map(|item| match item {
      TopLevel::Env(block) => Some(block),
      _ => None,
    })?;
    Some(self.lower_env_block(block))
  }

  fn lower_env_block(&mut self, block: &EnvBlock) -> Node {
    let entries = block
      .entries
      .iter()
      .map(|entry| self.lower_env_entry(entry).into_item())
      .collect();
    Node::composite("env", entries)
  }

  /// One env entry: a `type`, an optional `default`, and a `source` link.
  fn lower_env_entry(&mut self, entry: &EnvEntry) -> Node {
    let map_name = format!("env.{}", entry.name);
    self.push_sourcemap(&map_name, &entry.span);

    let mut payload = vec![Node::string("type", entry.ty.clone()).into_item()];
    if let Some(default) = &entry.default {
      payload.push(self.lower_env_default(default).into_item());
    }
    payload.push(self.source_link(&map_name).into_item());
    Node::named("entry", entry.name.clone(), payload)
  }

  /// An env `default` value. The slice supports a string-literal default,
  /// emitted as a single-scalar leaf.
  fn lower_env_default(&self, default: &Expr) -> Node {
    match &default.kind {
      ExprKind::StringLit(value) => Node::string("default", value.clone()),
      // List/typed defaults arrive with richer env value parsing; the slice
      // grammar only produces a string-literal default.
      _ => Node::string("default", expr_debug_text(default)),
    }
  }
}
