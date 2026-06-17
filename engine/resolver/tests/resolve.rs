//! Integration tests: resolve hand-written IR fixtures against a registry and
//! assert on the dumped resolved plan.
//!
//! These fixtures mirror the examples in `planning/docs/ir_schema.md` and
//! `planning/docs/ir/dependency-and-safety.md`, exercising the dependency-graph
//! and safety passes against richer programs than the current grammar emits.
//! `tests/reconcile.rs` covers the live `parse → lower → resolve` path.

use resolver::resolve;
use serde_json::Value;

const DEPLOY_IR: &str = include_str!("fixtures/deploy.ir.json");
const DEPLOY_REGISTRY: &str = include_str!("fixtures/registry.deploy.json");
const CYCLE_IR: &str = include_str!("fixtures/cycle.ir.json");
const MISSING_DEP_IR: &str = include_str!("fixtures/missing-dep.ir.json");
const BASIC_REGISTRY: &str = include_str!("../../../test/fixtures/engine/registry.basic.json");

/// Resolve a fixture and return the plan as parsed JSON for inspection.
fn resolved_plan(ir: &str, registry: &str) -> (Value, bool) {
  let outcome = resolve(ir, registry).expect("fixture inputs parse");
  let plan: Value = serde_json::from_str(&outcome.plan.to_json()).expect("plan is valid json");
  (plan, outcome.is_ok())
}

#[test]
fn deploy_fixture_resolves_cleanly() {
  let outcome = resolve(DEPLOY_IR, DEPLOY_REGISTRY).expect("fixture parses");
  assert!(
    outcome.is_ok(),
    "expected no errors, got: {:?}",
    outcome.errors()
  );
}

#[test]
fn deploy_plan_pins_entrypoint() {
  let (plan, _) = resolved_plan(DEPLOY_IR, DEPLOY_REGISTRY);
  assert_eq!(plan["entrypoint"], Value::String("deploy".to_owned()));
}

#[test]
fn deploy_topo_order_places_build_before_deploy() {
  let (plan, _) = resolved_plan(DEPLOY_IR, DEPLOY_REGISTRY);
  let order: Vec<String> = plan["graph"]["topo_order"]
    .as_array()
    .expect("topo_order array")
    .iter()
    .map(|v| v.as_str().unwrap().to_owned())
    .collect();

  let build_at = order.iter().position(|n| n == "build").unwrap();
  let deploy_at = order.iter().position(|n| n == "deploy").unwrap();
  assert!(
    build_at < deploy_at,
    "build must precede deploy in {order:?}"
  );
}

#[test]
fn deploy_safety_marks_remote_with_skip_target() {
  let (plan, _) = resolved_plan(DEPLOY_IR, DEPLOY_REGISTRY);
  let pipelines = plan["safety"]["pipelines"]
    .as_array()
    .expect("pipelines array");

  let deploy = pipelines
    .iter()
    .find(|p| p["pipeline"] == "deploy")
    .expect("deploy safety present");

  assert_eq!(deploy["markers"], serde_json::json!(["remote"]));

  let skips = deploy["skips"].as_array().expect("skips array");
  assert_eq!(skips.len(), 1);
  assert_eq!(skips[0]["safety"], "remote");
  assert_eq!(skips[0]["flag"], "allow-remote");
  assert_eq!(skips[0]["propagates_to"], serde_json::json!(["DEPLOY_URL"]));
}

#[test]
fn deploy_env_surface_carries_typed_entries() {
  let (plan, _) = resolved_plan(DEPLOY_IR, DEPLOY_REGISTRY);
  let entries = plan["env"]["entries"].as_array().expect("entries array");

  let token = entries
    .iter()
    .find(|e| e["name"] == "DEPLOY_TOKEN")
    .expect("DEPLOY_TOKEN present");

  assert_eq!(token["ty"], "secret");
  assert_eq!(token["secret"], Value::Bool(true));
  assert_eq!(token["required"], Value::Bool(true));
}

#[test]
fn cycle_fixture_is_rejected_with_cycle_error() {
  let outcome = resolve(CYCLE_IR, BASIC_REGISTRY).expect("fixture parses");

  assert!(!outcome.is_ok());
  assert!(
    outcome.errors().iter().any(|d| d.key == "dependency-cycle"),
    "expected dependency-cycle, got: {:?}",
    outcome.errors()
  );

  let plan: Value = serde_json::from_str(&outcome.plan.to_json()).unwrap();
  assert!(
    plan["graph"]["topo_order"].as_array().unwrap().is_empty(),
    "a cycle should leave no total order"
  );
}

#[test]
fn missing_dependency_fixture_is_rejected() {
  let outcome = resolve(MISSING_DEP_IR, BASIC_REGISTRY).expect("fixture parses");

  assert!(!outcome.is_ok());
  let missing = outcome
    .errors()
    .into_iter()
    .find(|d| d.key == "missing-dependency")
    .expect("missing-dependency diagnostic");

  assert_eq!(missing.context["dependency"], "configure");
  assert_eq!(missing.context["consumer"], "release");
}

#[test]
fn plan_dump_is_deterministic() {
  let (first, _) = resolved_plan(DEPLOY_IR, DEPLOY_REGISTRY);
  let (second, _) = resolved_plan(DEPLOY_IR, DEPLOY_REGISTRY);
  assert_eq!(first, second, "plan dump must be stable across runs");
}
