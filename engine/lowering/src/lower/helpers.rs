//! Free helper functions shared across the lowering submodules: file-shape
//! queries, argument/dependency lowering, and span/name formatting. These
//! carry no file identity, so they are plain functions rather than methods.

use crate::ir::{Item, Node, Scalar};
use ast::{Expr, ExprKind, File, InfixOp, PipelineDecl, PipelineMarker, TopLevel, UseDecl};

/// The main pipeline's name, used as the file-level entrypoint.
pub(super) fn entrypoint_name(file: &File) -> Option<String> {
  pipelines(file)
    .find(|pipeline| pipeline.is_main)
    .map(|pipeline| pipeline.name.clone())
}

/// All pipeline declarations in the file, in order.
pub(super) fn pipelines(file: &File) -> impl Iterator<Item = &PipelineDecl> {
  file.items.iter().filter_map(|item| match item {
    TopLevel::Pipeline(pipeline) => Some(pipeline),
    _ => None,
  })
}

/// Build a `need`/`want` node from dependency refs, or `None` when empty.
pub(super) fn lower_need_refs(role: &'static str, refs: &[ast::NeedRef]) -> Option<Node> {
  if refs.is_empty() {
    return None;
  }
  let items = refs
    .iter()
    .map(|need| need_ref_node(need).into_item())
    .collect();
  Some(Node::composite(role, items))
}

/// One dependency ref: `var`, `pipeline`, or a bare named ref.
fn need_ref_node(need: &ast::NeedRef) -> Node {
  match need {
    ast::NeedRef::Var(name) => Node::string("var", name.clone()),
    ast::NeedRef::Pipeline(name) => Node::string("pipeline", name.clone()),
    ast::NeedRef::Name(name) => Node::string("pipeline", name.clone()),
  }
}

/// A `span` node carrying `start`/`end` `[line, column, byte]` tuples.
///
/// The AST span tracks line/column but not byte offsets, so byte is emitted as
/// `0`. Real byte offsets arrive when the lexer threads them into `AstSpan`.
pub(super) fn span_node(span: &ast::AstSpan) -> Node {
  Node::composite(
    "span",
    vec![
      Node::scalars(
        "start",
        vec![
          Scalar::Int(span.start_line as i64),
          Scalar::Int(span.start_col as i64),
          Scalar::Int(0),
        ],
      )
      .into_item(),
      Node::scalars(
        "end",
        vec![
          Scalar::Int(span.end_line as i64),
          Scalar::Int(span.end_col as i64),
          Scalar::Int(0),
        ],
      )
      .into_item(),
    ],
  )
}

/// Insert `node` immediately before a trailing `source` link in a call's
/// payload, keeping `source` last per the schema's call-node ordering.
pub(super) fn insert_before_source(call: &mut Node, node: Node) {
  if let Some(crate::ir::Payload::Items(items)) = call.payload.as_mut() {
    let at = items.iter().position(is_source_item).unwrap_or(items.len());
    items.insert(at, node.into_item());
  }
}

fn is_source_item(item: &Item) -> bool {
  matches!(item, Item::Node(node) if node.role == "source")
}

pub(super) fn safety_marker_name(marker: &PipelineMarker) -> &'static str {
  match marker {
    PipelineMarker::Remote => "remote",
    PipelineMarker::Dangerous => "dangerous",
    PipelineMarker::Deprecated => "deprecated",
  }
}

pub(super) fn infix_op_name(op: &InfixOp) -> &'static str {
  match op {
    InfixOp::Eq => "eq",
  }
}

/// The default import alias when `@use` omits an explicit alias: the last path
/// segment (pipeline imports drop the `.ops` suffix).
pub(super) fn import_default_alias(decl: &UseDecl) -> String {
  decl
    .path
    .segments
    .last()
    .map(|segment| segment.trim_end_matches(".ops").to_string())
    .unwrap_or_else(|| decl.path.raw.clone())
}

/// The basename of a path string, falling back to the whole string.
pub(super) fn basename_of(path: &str) -> String {
  path.rsplit(['/', '\\']).next().unwrap_or(path).to_string()
}

/// Debug fallback for an expression the slice does not yet structurally lower.
pub(super) fn expr_debug_text(expr: &Expr) -> String {
  match &expr.kind {
    ExprKind::Var(name) => format!("${name}"),
    ExprKind::StringLit(value) => value.clone(),
    ExprKind::Infix(infix) => format!(
      "{} {} {}",
      expr_debug_text(&infix.left),
      infix_op_name(&infix.op),
      expr_debug_text(&infix.right),
    ),
  }
}
