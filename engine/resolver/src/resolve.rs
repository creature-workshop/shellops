//! Resolution orchestration.
//!
//! [`resolve`] runs each pass and collects diagnostics. Diagnostics split by
//! severity: errors mean the plan is incomplete (missing deps, cycles, unknown
//! targets, env conflicts), warnings are advisory (unresolved vars, deprecated
//! calls). The plan is always returned so callers can dump it for inspection
//! even when errors are present.

use crate::ir::IrFile;
use crate::outcome::{LoadError, ResolveOutcome};
use crate::plan::ResolvedPlan;
use crate::registry::Registry;
use crate::{env, graph, safety, validate};

/// Resolve raw IR and registry JSON text into a plan plus diagnostics.
pub fn resolve(ir_text: &str, registry_text: &str) -> Result<ResolveOutcome, LoadError> {
  let file = IrFile::from_json(ir_text).map_err(LoadError::Ir)?;
  let registry = Registry::from_json(registry_text).map_err(LoadError::Registry)?;
  Ok(resolve_file(&file, &registry))
}

/// Resolve an already-decoded IR file against a decoded registry.
///
/// Runs the graph, env, safety, and validation passes in order, threading
/// their diagnostics into one collection and assembling the plan artifact.
pub fn resolve_file(file: &IrFile, registry: &Registry) -> ResolveOutcome {
  let mut diagnostics = Vec::new();

  let (dependency_graph, graph_diagnostics) = graph::build(file);
  diagnostics.extend(graph_diagnostics);

  let (env_surface, env_diagnostics) = env::build(file);
  diagnostics.extend(env_diagnostics);

  let safety_report = safety::build(file, registry, &dependency_graph);

  diagnostics.extend(validate::run(file, registry, &env_surface));

  let plan = ResolvedPlan::new(
    file.entrypoint(),
    dependency_graph,
    env_surface,
    safety_report,
  );

  ResolveOutcome { plan, diagnostics }
}

#[cfg(test)]
mod tests {
  use super::*;

  const BASIC: &str = include_str!("../../../test/fixtures/engine/registry.basic.json");

  fn ir(json: serde_json::Value) -> String {
    json.to_string()
  }

  #[test]
  fn clean_file_resolves_without_errors() {
    let text = ir(serde_json::json!({
      "role": "file",
      "payload": [
        { "role": "entrypoint", "payload": "main" },
        {
          "role": "pipeline",
          "name": "main",
          "payload": [
            { "role": "entrypoint" },
            { "role": "call", "payload": [{ "role": "target", "payload": "log.info" }] }
          ]
        }
      ]
    }));

    let outcome = resolve(&text, BASIC).expect("inputs parse");

    assert!(outcome.is_ok());
    assert_eq!(outcome.plan.entrypoint.as_deref(), Some("main"));
  }

  #[test]
  fn unknown_target_blocks_resolution() {
    let text = ir(serde_json::json!({
      "role": "file",
      "payload": [{
        "role": "pipeline",
        "name": "main",
        "payload": [{ "role": "call", "payload": [{ "role": "target", "payload": "no.such-op" }] }]
      }]
    }));

    let outcome = resolve(&text, BASIC).expect("inputs parse");

    assert!(!outcome.is_ok());
    assert!(
      outcome
        .errors()
        .iter()
        .any(|d| d.key == "unknown-call-target")
    );
  }

  #[test]
  fn malformed_ir_is_a_load_error() {
    let result = resolve("{ not json", BASIC);
    assert!(matches!(result, Err(LoadError::Ir(_))));
  }

  #[test]
  fn plan_serializes_to_json_with_schema_marker() {
    let text = ir(serde_json::json!({
      "role": "file",
      "payload": [{ "role": "pipeline", "name": "main", "payload": [] }]
    }));

    let outcome = resolve(&text, BASIC).expect("inputs parse");
    let json = outcome.plan.to_json();

    assert!(json.contains("shellops-resolved-plan"));
    assert!(json.contains("\"graph\""));
    assert!(json.contains("\"env\""));
    assert!(json.contains("\"safety\""));
  }
}
