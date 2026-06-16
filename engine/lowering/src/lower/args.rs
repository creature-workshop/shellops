//! Lowering for a call's `( ArgList? )` invocation arguments.
//!
//! Turns each [`ast::InvocationArg`] into its IR sub-role under the `args`
//! node, per the args vocabulary in `planning/docs/ir_schema.md`:
//! `positional`, `named` (with a `name` attribute), and `spread`. A leaf atom
//! collapses to a scalar; a `$var` reference or object value is wrapped so its
//! operand node(s) survive; an object literal becomes a list of `entry` nodes.

use crate::ir::{Item, Node};
use ast::{ArgAtom, ArgValue, InvocationArg, InvocationArgKind, ObjectEntry, ObjectKey, Step};

/// The IR payload form an argument value lowers to: a bare scalar (a literal or
/// bare-ident atom) or a list of operand items (a `var` atom, or an object's
/// `entry` nodes). Lets `positional`, `named`, and `entry` share one decision.
enum ArgPayload {
  Scalar(String),
  Items(Vec<Item>),
}

/// Build the `args` node for a step, or `None` when the call takes no arguments
/// (a bare `()` lowers to no `args` node at all).
pub(super) fn call_args(step: &Step) -> Option<Node> {
  let args = &step.invocation.args;
  if args.is_empty() {
    return None;
  }
  let items = args.iter().map(|arg| lower_arg(arg).into_item()).collect();
  Some(Node::composite("args", items))
}

/// Lower one argument to its sub-role: `positional`, `named`, or `spread`.
fn lower_arg(arg: &InvocationArg) -> Node {
  match &arg.kind {
    InvocationArgKind::Positional(value) => positional_arg(value),
    InvocationArgKind::Named { name, value } => named_arg(name, value),
    InvocationArgKind::Spread(name) => spread_arg(name),
  }
}

/// A `positional` argument: a literal/ident atom is a scalar leaf; a `var` or
/// object value wraps its operand node(s).
fn positional_arg(value: &ArgValue) -> Node {
  match arg_value_payload(value) {
    ArgPayload::Scalar(text) => Node::string("positional", text),
    ArgPayload::Items(items) => Node::composite("positional", items),
  }
}

/// A `named` argument: the `name` attribute plus the value, lowered like a
/// `positional_arg` payload.
fn named_arg(name: &str, value: &ArgValue) -> Node {
  match arg_value_payload(value) {
    ArgPayload::Scalar(text) => Node::named_string("named", name.to_string(), text),
    ArgPayload::Items(items) => Node::named("named", name.to_string(), items),
  }
}

/// A `spread` argument (`...$VAR`): the spread source as a wrapped `var`
/// operand, matching how `var` references appear elsewhere in the IR.
fn spread_arg(name: &str) -> Node {
  Node::composite(
    "spread",
    vec![Node::string("var", name.to_string()).into_item()],
  )
}

/// Lower an `ArgValue` to its payload form, shared by positional and named args.
fn arg_value_payload(value: &ArgValue) -> ArgPayload {
  match value {
    ArgValue::Atom(atom) => atom_payload(atom),
    ArgValue::Object(entries) => {
      let items = entries
        .iter()
        .map(|entry| object_entry(entry).into_item())
        .collect();
      ArgPayload::Items(items)
    }
  }
}

/// Lower a leaf atom: a literal or bare ident is a string scalar; a `$var`
/// reference becomes a wrapped `var` operand node.
fn atom_payload(atom: &ArgAtom) -> ArgPayload {
  match atom {
    ArgAtom::Literal(value) | ArgAtom::Ident(value) => ArgPayload::Scalar(value.clone()),
    ArgAtom::Var(name) => ArgPayload::Items(vec![Node::string("var", name.clone()).into_item()]),
  }
}

/// One object-literal `entry`: the key as `name`, the atom value as payload
/// (scalar leaf, or a wrapped `var` operand).
fn object_entry(entry: &ObjectEntry) -> Node {
  let name = object_key_text(&entry.key);
  match atom_payload(&entry.value) {
    ArgPayload::Scalar(text) => Node::named_string("entry", name, text),
    ArgPayload::Items(items) => Node::named("entry", name, items),
  }
}

/// An object key's text — `IDENT` or `STRING_LIT` both surface as the key name.
fn object_key_text(key: &ObjectKey) -> String {
  match key {
    ObjectKey::Ident(text) | ObjectKey::Literal(text) => text.clone(),
  }
}

#[cfg(test)]
mod tests {
  use super::*;
  use ast::AstSpan;

  fn arg(kind: InvocationArgKind) -> InvocationArg {
    InvocationArg {
      kind,
      span: AstSpan::dummy(),
    }
  }

  fn atom(value: ArgAtom) -> ArgValue {
    ArgValue::Atom(value)
  }

  #[test]
  fn positional_literal_collapses_to_a_scalar_leaf() {
    let node = lower_arg(&arg(InvocationArgKind::Positional(atom(ArgAtom::Literal(
      "on main".into(),
    )))));
    assert_eq!(node, Node::string("positional", "on main"));
  }

  #[test]
  fn positional_var_wraps_a_var_operand() {
    let node = lower_arg(&arg(InvocationArgKind::Positional(atom(ArgAtom::Var(
      "BRANCH".into(),
    )))));
    assert_eq!(
      node,
      Node::composite(
        "positional",
        vec![Node::string("var", "BRANCH").into_item()]
      )
    );
  }

  #[test]
  fn named_ident_carries_name_and_scalar_payload() {
    let node = lower_arg(&arg(InvocationArgKind::Named {
      name: "threshold".into(),
      value: atom(ArgAtom::Ident("80".into())),
    }));
    assert_eq!(node, Node::named_string("named", "threshold", "80"));
  }

  #[test]
  fn named_var_wraps_a_var_operand() {
    let node = lower_arg(&arg(InvocationArgKind::Named {
      name: "target".into(),
      value: atom(ArgAtom::Var("DEPLOY_TARGET".into())),
    }));
    assert_eq!(
      node,
      Node::named(
        "named",
        "target",
        vec![Node::string("var", "DEPLOY_TARGET").into_item()]
      )
    );
  }

  #[test]
  fn named_object_lowers_each_entry() {
    let node = lower_arg(&arg(InvocationArgKind::Named {
      name: "overrides".into(),
      value: ArgValue::Object(vec![ObjectEntry {
        key: ObjectKey::Literal("foo.sh".into()),
        value: ArgAtom::Ident("50".into()),
      }]),
    }));
    assert_eq!(
      node,
      Node::named(
        "named",
        "overrides",
        vec![Node::named_string("entry", "foo.sh", "50").into_item()]
      )
    );
  }

  #[test]
  fn spread_wraps_its_var_source() {
    let node = lower_arg(&arg(InvocationArgKind::Spread("STAGED_FILES".into())));
    assert_eq!(
      node,
      Node::composite(
        "spread",
        vec![Node::string("var", "STAGED_FILES").into_item()]
      )
    );
  }
}
