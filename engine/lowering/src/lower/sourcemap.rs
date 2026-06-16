//! The sourcemap: per-statement path allocation ([`StatementIndex`]) and the
//! `sourcemap` node assembly, plus `source` links back into it.

use crate::ir::Node;

use super::Lowerer;
use super::helpers::span_node;

/// Allocates per-statement sourcemap paths (`<prefix>.<index>`) and records
/// each statement's span as it is consumed.
pub(super) struct StatementIndex {
  prefix: String,
  next: usize,
}

impl StatementIndex {
  pub(super) fn new(pipeline: &str) -> Self {
    StatementIndex {
      prefix: format!("pipelines.{pipeline}"),
      next: 0,
    }
  }

  pub(super) fn from_prefix(prefix: &str) -> Self {
    StatementIndex {
      prefix: prefix.to_string(),
      next: 0,
    }
  }

  /// Allocate the next sourcemap path and register the statement's span.
  pub(super) fn next(&mut self, span: &ast::AstSpan, lowerer: &mut Lowerer) -> String {
    let map_name = format!("{}.{}", self.prefix, self.next);
    self.next += 1;
    lowerer.push_sourcemap(&map_name, span);
    map_name
  }
}

impl Lowerer {
  /// A `source` link pointing at a sourcemap node by its JSON-pointer path.
  pub(super) fn source_link(&self, map_name: &str) -> Node {
    Node::string("source", format!("#/sourcemap/{map_name}"))
  }

  /// Append a sourcemap `node` for `map_name` spanning `span`.
  pub(super) fn push_sourcemap(&mut self, map_name: &str, span: &ast::AstSpan) {
    let node = Node::named(
      "node",
      map_name.to_string(),
      vec![
        Node::string("source", self.source_id.clone()).into_item(),
        span_node(span).into_item(),
      ],
    );
    self.sourcemap.push(node.into_item());
  }

  pub(super) fn lower_sourcemap(&mut self) -> Node {
    Node::composite("sourcemap", std::mem::take(&mut self.sourcemap))
  }
}
