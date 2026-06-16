//! Lowering of pipeline declarations: safety markers, the statement body
//! (steps, bindings, branches), and the canonical `call` node.

use crate::ir::{Item, Node};
use ast::{Binding, Branch, Case, Expr, ImperBlock, PipelineDecl, PipelineMarker, Statement, Step};

use super::Lowerer;
use super::args::call_args;
use super::helpers::{insert_before_source, lower_need_refs, safety_marker_name};
use super::sourcemap::StatementIndex;

impl Lowerer {
  pub(super) fn lower_pipeline(&mut self, pipeline: &PipelineDecl) -> Node {
    let map_name = format!("pipelines.{}", pipeline.name);
    self.push_sourcemap(&map_name, &pipeline.span);

    let mut payload = Vec::new();
    if pipeline.is_main {
      payload.push(Node::marker("entrypoint").into_item());
    }
    for marker in &pipeline.markers {
      payload.push(self.lower_safety_marker(marker).into_item());
    }

    let mut index = StatementIndex::new(&pipeline.name);
    for statement in &pipeline.block.body {
      if let Some(item) = self.lower_statement(statement, &mut index) {
        payload.push(item);
      }
    }
    Node::named("pipeline", pipeline.name.clone(), payload)
  }

  /// A pipeline marker lowers to a `safety` node carrying the marker name.
  fn lower_safety_marker(&self, marker: &PipelineMarker) -> Node {
    Node::string("safety", safety_marker_name(marker))
  }

  /// Lower one pipeline-body statement. Returns `None` for statements that do
  /// not appear in the IR body (comments). The `index` allocates the per-step
  /// sourcemap path so emitter diagnostics can point back at the source.
  fn lower_statement(&mut self, statement: &Statement, index: &mut StatementIndex) -> Option<Item> {
    match statement {
      Statement::Step(step) => Some(self.lower_step_statement(step, index).into_item()),
      Statement::Binding(binding) => Some(self.lower_binding_statement(binding, index).into_item()),
      Statement::Branch(branch) => Some(self.lower_branch_statement(branch, index).into_item()),
      Statement::Comment(_) => None,
    }
  }

  /// A bare step statement lowers to a `call` node with a `source` link.
  fn lower_step_statement(&mut self, step: &Step, index: &mut StatementIndex) -> Node {
    let map_name = index.next(&step.span, self);
    self.lower_call(step, &map_name)
  }

  /// A typed binding (`@type NAME = step()`) lowers to the step's `call` node
  /// with a `capture` of the binding name. The captured type stays implicit in
  /// the slice; the resolver attaches it from the registry signature.
  fn lower_binding_statement(&mut self, binding: &Binding, index: &mut StatementIndex) -> Node {
    let map_name = index.next(&binding.span, self);
    let mut call = self.lower_call(&binding.step, &map_name);
    insert_before_source(&mut call, Node::string("capture", binding.name.clone()));
    call
  }

  /// An `if` branch lowers to a `branch` node of `case` clauses. The slice has
  /// a single `if` case; `elif`/`else` clauses extend the same array.
  fn lower_branch_statement(&mut self, branch: &Branch, index: &mut StatementIndex) -> Node {
    let map_name = index.next(&branch.span, self);
    let mut clauses = Vec::new();
    for case in &branch.cases {
      clauses.push(self.lower_case(case, &map_name).into_item());
    }
    Node::composite("branch", clauses)
  }

  /// One branch clause: an optional `when` condition followed by the body
  /// steps. A clause with no condition is the `default` (else) clause.
  fn lower_case(&mut self, case: &Case, branch_map: &str) -> Node {
    let mut payload = Vec::new();
    let role = match &case.when {
      Some(condition) => {
        payload.push(self.lower_when(condition).into_item());
        "case"
      }
      None => "default",
    };
    payload.extend(self.lower_block_body(&case.body, branch_map));
    Node::composite(role, payload)
  }

  /// A `when` condition wrapping a lowered expression.
  fn lower_when(&self, condition: &Expr) -> Node {
    Node::composite("when", vec![self.lower_expr(condition).into_item()])
  }

  /// Lower the steps inside a control-flow block, allocating per-step
  /// sourcemap entries under the enclosing branch path.
  fn lower_block_body(&mut self, block: &ImperBlock, branch_map: &str) -> Vec<Item> {
    let mut index = StatementIndex::from_prefix(branch_map);
    let mut items = Vec::new();
    for statement in &block.body {
      if let Some(item) = self.lower_statement(statement, &mut index) {
        items.push(item);
      }
    }
    items
  }

  /// The canonical `call` node: a `target`, optional `args`, dependency and
  /// binding modifiers, and a `source` link to `map_name`.
  fn lower_call(&self, step: &Step, map_name: &str) -> Node {
    let mut payload = vec![Node::string("target", step.qualified_name()).into_item()];

    if let Some(args) = call_args(step) {
      payload.push(args.into_item());
    }
    if let Some(need) = lower_need_refs("need", &step.needs) {
      payload.push(need.into_item());
    }
    if let Some(want) = lower_need_refs("want", &step.wants) {
      payload.push(want.into_item());
    }
    if let Some(export) = &step.export {
      payload.push(Node::string("export", export.clone()).into_item());
    }
    if let Some(name) = &step.name {
      payload.push(Node::string("capture", name.clone()).into_item());
    }
    payload.push(self.source_link(map_name).into_item());
    Node::composite("call", payload)
  }
}
