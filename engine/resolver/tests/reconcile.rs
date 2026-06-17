//! End-to-end reconciliation: a real `parse → lower` IR document resolves.
//!
//! Proves the resolver consumes live lowering output, not only hand-written
//! fixtures — the `basic.ops` slice lowers and resolves to a clean plan.

use std::path::Path;

use serde_json::Value;

const BASIC_OPS: &str = include_str!("../../../test/fixtures/engine/basic.ops");
const REGISTRY: &str = include_str!("../../../test/fixtures/engine/registry.basic.json");

/// Lower `.ops` source to IR JSON through the live parser and lowering passes.
fn lower_to_ir(name: &str, source: &str) -> String {
  let file = parser::parse(Path::new(name), source).expect("source parses");
  lowering::lower(name, source, &file).to_json()
}

#[test]
fn basic_ops_resolves_against_live_lowering() {
  let ir = lower_to_ir("basic.ops", BASIC_OPS);
  let outcome = resolver::resolve(&ir, REGISTRY).expect("inputs parse");

  assert!(
    outcome.is_ok(),
    "expected a clean plan, got: {:?}",
    outcome.errors()
  );

  let plan: Value = serde_json::from_str(&outcome.plan.to_json()).expect("plan is valid json");
  assert_eq!(plan["entrypoint"], "release");

  let env_names: Vec<&str> = plan["env"]["entries"]
    .as_array()
    .expect("env entries array")
    .iter()
    .map(|entry| entry["name"].as_str().expect("entry name"))
    .collect();
  assert!(
    env_names.contains(&"MAIN_BRANCH"),
    "env surface should carry MAIN_BRANCH, got {env_names:?}"
  );
}
