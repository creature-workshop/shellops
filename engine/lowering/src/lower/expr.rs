//! Lowering of `when`-condition expressions: infix comparisons and their
//! operands.

use crate::ir::Node;
use ast::{Expr, ExprKind, InfixExpr};

use super::Lowerer;
use super::helpers::infix_op_name;

impl Lowerer {
  /// Lower a `when`-condition expression to its IR node, dispatching on kind.
  /// The slice's conditions are infix comparisons; a bare `var` is the only
  /// other shape the grammar can reach here.
  pub(super) fn lower_expr(&self, expr: &Expr) -> Node {
    match &expr.kind {
      ExprKind::Var(name) => Node::string("var", name.clone()),
      ExprKind::StringLit(value) => Node::string("literal", value.clone()),
      ExprKind::Infix(infix) => self.lower_infix(infix),
    }
  }

  /// An infix expression lowers to an `expr` node with `op`, `left`, `right`.
  /// `left` and `right` are composite so they can hold `var`/`call` operands;
  /// a string-literal operand collapses to a scalar leaf.
  fn lower_infix(&self, infix: &InfixExpr) -> Node {
    Node::composite(
      "expr",
      vec![
        Node::string("op", infix_op_name(&infix.op)).into_item(),
        self.lower_operand("left", &infix.left).into_item(),
        self.lower_operand("right", &infix.right).into_item(),
      ],
    )
  }

  /// One infix operand. A string literal collapses to a `<side>` scalar leaf
  /// (per `ir/control-flow.md`'s `right: "main"`); anything else is wrapped in
  /// a composite holding its operand node.
  fn lower_operand(&self, side: &'static str, operand: &Expr) -> Node {
    match &operand.kind {
      ExprKind::StringLit(value) => Node::string(side, value.clone()),
      ExprKind::Var(name) => {
        Node::composite(side, vec![Node::string("var", name.clone()).into_item()])
      }
      ExprKind::Infix(infix) => Node::composite(side, vec![self.lower_infix(infix).into_item()]),
    }
  }
}
