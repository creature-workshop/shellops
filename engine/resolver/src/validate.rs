//! Call-target validation, basic branch handling, and var-need resolution.
//!
//! Validation walks every pipeline body — including `branch` / `case`
//! clauses and nested block-op bodies — and checks each `call` target. A
//! target resolves if it names a same-file pipeline (checked first, per the
//! naming rule) or a registered op; otherwise it is an unknown-target error.
//!
//! Var-needs (`{ "role": "var", "payload": "NAME" }`) resolve to an env
//! constant or an exporting step; an unresolved var is a warning at this slice
//! scope. Calls to `deprecated` ops emit warnings rather than errors.

use crate::env::EnvSurface;
use crate::error;
use crate::graph::DepRef;
use crate::ir::{IrFile, IrNode};
use crate::registry::Registry;
use errors::Diagnostic;
use std::collections::BTreeSet;

/// Validate every pipeline body against the registry and same-file pipelines.
pub fn run(file: &IrFile, registry: &Registry, env: &EnvSurface) -> Vec<Diagnostic> {
  let mut diagnostics = Vec::new();
  let pipeline_names = pipeline_name_set(file);
  let exported = exported_names(file);
  let env_names: BTreeSet<String> = env.entries.iter().map(|e| e.name.clone()).collect();

  for pipeline in file.pipelines() {
    let Some(consumer) = pipeline.name.clone() else {
      continue;
    };
    validate_calls(
      &pipeline,
      &consumer,
      registry,
      &pipeline_names,
      &mut diagnostics,
    );
    validate_var_needs(
      &pipeline,
      &consumer,
      &env_names,
      &exported,
      &mut diagnostics,
    );
  }

  diagnostics
}

/// Check every call target reachable from a pipeline body.
fn validate_calls(
  pipeline: &IrNode,
  consumer: &str,
  registry: &Registry,
  pipeline_names: &BTreeSet<String>,
  diagnostics: &mut Vec<Diagnostic>,
) {
  for call in reachable_calls(pipeline) {
    let Some(target) = call.child_str("target") else {
      continue;
    };
    classify_call_target(consumer, &target, registry, pipeline_names, diagnostics);
  }
}

/// Resolve one call target, recording an error or a deprecation warning.
fn classify_call_target(
  consumer: &str,
  target: &str,
  registry: &Registry,
  pipeline_names: &BTreeSet<String>,
  diagnostics: &mut Vec<Diagnostic>,
) {
  if pipeline_names.contains(target) {
    return;
  }

  let Some(op) = registry.op(target) else {
    diagnostics.push(error::unknown_target(consumer, target));
    return;
  };

  if op.safety.iter().any(|marker| marker == "deprecated") {
    diagnostics.push(error::deprecated_call(consumer, target));
  }
}

/// Every `call` reachable from a pipeline, descending into branch clauses and
/// block-op bodies so control flow does not hide invocations from validation.
fn reachable_calls(pipeline: &IrNode) -> Vec<IrNode> {
  let mut calls = Vec::new();
  collect_reachable_calls(pipeline, &mut calls);
  calls
}

/// Recursive worker for [`reachable_calls`].
///
/// Direct `call` children are validated and descended into (block-op bodies).
/// `branch` clauses (`case` / `when`) are descended into structurally so calls
/// inside conditional arms are still reached.
fn collect_reachable_calls(node: &IrNode, calls: &mut Vec<IrNode>) {
  for child in node.children() {
    match child.role.as_str() {
      "call" => {
        collect_reachable_calls(&child, calls);
        calls.push(child);
      }
      "branch" | "case" | "when" => collect_reachable_calls(&child, calls),
      _ => {}
    }
  }
}

/// Check each var-need against the env surface and exported values.
fn validate_var_needs(
  pipeline: &IrNode,
  consumer: &str,
  env_names: &BTreeSet<String>,
  exported: &BTreeSet<String>,
  diagnostics: &mut Vec<Diagnostic>,
) {
  for var in var_needs(pipeline) {
    if !env_names.contains(&var) && !exported.contains(&var) {
      diagnostics.push(error::unresolved_var(consumer, &var));
    }
  }
}

/// The var names a pipeline depends on via `need` / `want`.
fn var_needs(pipeline: &IrNode) -> Vec<String> {
  let mut vars = Vec::new();
  for role in ["need", "want"] {
    for decorator in pipeline.find_all(role) {
      for child in decorator.children() {
        if let Some(DepRef::Var(name)) = dep_ref(&child) {
          vars.push(name);
        }
      }
    }
  }
  // Var-needs may also sit on individual calls.
  for call in reachable_calls(pipeline) {
    for decorator in call.find_all("need") {
      for child in decorator.children() {
        if let Some(DepRef::Var(name)) = dep_ref(&child) {
          vars.push(name);
        }
      }
    }
  }
  vars
}

/// Decode a `need` / `want` child into a [`DepRef`].
fn dep_ref(node: &IrNode) -> Option<DepRef> {
  let name = node.payload_str()?.to_owned();
  match node.role.as_str() {
    "pipeline" => Some(DepRef::Pipeline(name)),
    "var" => Some(DepRef::Var(name)),
    "step" => Some(DepRef::Step(name)),
    _ => None,
  }
}

/// The set of declared same-file pipeline names.
fn pipeline_name_set(file: &IrFile) -> BTreeSet<String> {
  file
    .pipelines()
    .iter()
    .filter_map(|p| p.name.clone())
    .collect()
}

/// Every value name exported by any call in the file.
fn exported_names(file: &IrFile) -> BTreeSet<String> {
  let mut exported = BTreeSet::new();
  for pipeline in file.pipelines() {
    for call in reachable_calls(&pipeline) {
      if let Some(name) = call.child_str("export") {
        exported.insert(name);
      }
    }
  }
  exported
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::ir::{IrFile, IrNode};

  const BASIC: &str = include_str!("../../../test/fixtures/engine/registry.basic.json");

  fn file(json: serde_json::Value) -> IrFile {
    IrFile::from_node(IrNode {
      role: "file".to_owned(),
      name: None,
      payload: json,
    })
  }

  fn registry() -> Registry {
    Registry::from_json(BASIC).expect("registry parses")
  }

  #[test]
  fn known_op_and_same_file_pipeline_targets_pass() {
    let ir = file(serde_json::json!([
      {
        "role": "pipeline",
        "name": "main",
        "payload": [
          { "role": "call", "payload": [{ "role": "target", "payload": "log.info" }] },
          { "role": "call", "payload": [{ "role": "target", "payload": "helper" }] }
        ]
      },
      { "role": "pipeline", "name": "helper", "payload": [] }
    ]));

    let diagnostics = run(&ir, &registry(), &EnvSurface::default());
    assert!(diagnostics.is_empty());
  }

  #[test]
  fn unknown_target_is_reported() {
    let ir = file(serde_json::json!([{
      "role": "pipeline",
      "name": "main",
      "payload": [{ "role": "call", "payload": [{ "role": "target", "payload": "ghost.op" }] }]
    }]));

    let diagnostics = run(&ir, &registry(), &EnvSurface::default());
    assert!(diagnostics.iter().any(|d| d.key == "unknown-call-target"));
  }

  #[test]
  fn calls_inside_branch_clauses_are_validated() {
    let ir = file(serde_json::json!([{
      "role": "pipeline",
      "name": "main",
      "payload": [{
        "role": "branch",
        "payload": [{
          "role": "case",
          "payload": [{ "role": "call", "payload": [{ "role": "target", "payload": "ghost.op" }] }]
        }]
      }]
    }]));

    let diagnostics = run(&ir, &registry(), &EnvSurface::default());
    assert!(diagnostics.iter().any(|d| d.key == "unknown-call-target"));
  }

  #[test]
  fn unresolved_var_need_warns() {
    let ir = file(serde_json::json!([{
      "role": "pipeline",
      "name": "main",
      "payload": [{ "role": "need", "payload": [{ "role": "var", "payload": "MISSING" }] }]
    }]));

    let diagnostics = run(&ir, &registry(), &EnvSurface::default());
    assert!(diagnostics.iter().any(|d| d.key == "unresolved-var"));
  }

  #[test]
  fn var_need_resolved_by_export_is_silent() {
    let ir = file(serde_json::json!([
      {
        "role": "pipeline",
        "name": "consumer",
        "payload": [{ "role": "need", "payload": [{ "role": "var", "payload": "VERSION" }] }]
      },
      {
        "role": "pipeline",
        "name": "producer",
        "payload": [{ "role": "call", "payload": [
          { "role": "target", "payload": "log.info" },
          { "role": "export", "payload": "VERSION" }
        ]}]
      }
    ]));

    let diagnostics = run(&ir, &registry(), &EnvSurface::default());
    assert!(!diagnostics.iter().any(|d| d.key == "unresolved-var"));
  }
}
