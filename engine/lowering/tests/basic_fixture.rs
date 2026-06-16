//! End-to-end lowering of the smoke-test fixture `basic.ops`.
//!
//! Parses the fixture, lowers it, and asserts the IR JSON matches the
//! `{ role, payload }` contract from `planning/docs/ir_schema.md`: the file
//! root markers, a `unit`, the user `source`, the top-level `entrypoint`, the
//! `env` block, the `release` pipeline (entrypoint marker, capture call, and
//! the `if` → `branch`/`case`/`when`/`expr` lowering), and a `sourcemap` with
//! one entry per statement.

use serde_json::Value;
use std::path::Path;

const BASIC_OPS: &str = include_str!("../../../test/fixtures/engine/basic.ops");

fn lower_basic() -> Value {
  let ast = parser::parse(Path::new("basic.ops"), BASIC_OPS).expect("fixture should parse");
  let document = lowering::lower("test/fixtures/engine/basic.ops", BASIC_OPS, &ast);
  serde_json::from_str(&document.to_json()).expect("IR should be valid JSON")
}

/// All payload items whose `role` matches.
fn items_by_role<'a>(payload: &'a Value, role: &str) -> Vec<&'a Value> {
  payload
    .as_array()
    .expect("payload should be an array")
    .iter()
    .filter(|item| item["role"] == role)
    .collect()
}

/// The single payload item with the given role.
fn item_by_role<'a>(payload: &'a Value, role: &str) -> &'a Value {
  let found = items_by_role(payload, role);
  assert_eq!(found.len(), 1, "expected exactly one `{role}` item");
  found[0]
}

#[test]
fn document_carries_schema_markers() {
  let ir = lower_basic();
  assert_eq!(ir["$schema"], "shellops-ir");
  assert_eq!(ir["ir_version"], "1.0");
  assert_eq!(ir["role"], "file");
}

#[test]
fn unit_records_logical_id_and_path() {
  let ir = lower_basic();
  let unit = item_by_role(&ir["payload"], "unit");
  assert_eq!(
    item_by_role(&unit["payload"], "id")["payload"],
    "file:basic.ops"
  );
  assert_eq!(
    item_by_role(&unit["payload"], "path")["payload"],
    "basic.ops"
  );
}

#[test]
fn user_source_embeds_content() {
  let ir = lower_basic();
  let source = item_by_role(&ir["payload"], "source");
  assert_eq!(source["name"], "file:basic.ops");
  assert_eq!(
    item_by_role(&source["payload"], "origin")["payload"],
    "user"
  );
  assert_eq!(
    item_by_role(&source["payload"], "content")["payload"],
    BASIC_OPS
  );
}

#[test]
fn top_level_entrypoint_names_the_main_pipeline() {
  let ir = lower_basic();
  let entrypoint = item_by_role(&ir["payload"], "entrypoint");
  assert_eq!(entrypoint["payload"], "release");
}

#[test]
fn env_entry_carries_type_default_and_source() {
  let ir = lower_basic();
  let env = item_by_role(&ir["payload"], "env");
  let entry = item_by_role(&env["payload"], "entry");
  assert_eq!(entry["name"], "MAIN_BRANCH");
  assert_eq!(item_by_role(&entry["payload"], "type")["payload"], "string");
  assert_eq!(
    item_by_role(&entry["payload"], "default")["payload"],
    "main"
  );
  assert_eq!(
    item_by_role(&entry["payload"], "source")["payload"],
    "#/sourcemap/env.MAIN_BRANCH"
  );
}

#[test]
fn pipeline_marks_entrypoint_and_captures_binding() {
  let ir = lower_basic();
  let pipeline = item_by_role(&ir["payload"], "pipeline");
  assert_eq!(pipeline["name"], "release");

  // The `main` keyword lowers to an `entrypoint` marker (no payload).
  let entrypoint = item_by_role(&pipeline["payload"], "entrypoint");
  assert!(entrypoint.get("payload").is_none(), "marker has no payload");

  // The first body statement is the typed binding's capture call.
  let calls = items_by_role(&pipeline["payload"], "call");
  let bind_call = calls[0];
  assert_eq!(
    item_by_role(&bind_call["payload"], "target")["payload"],
    "git.current-branch"
  );
  assert_eq!(
    item_by_role(&bind_call["payload"], "capture")["payload"],
    "BRANCH"
  );
  assert_eq!(
    item_by_role(&bind_call["payload"], "source")["payload"],
    "#/sourcemap/pipelines.release.0"
  );
}

#[test]
fn if_lowers_to_branch_case_when_expr() {
  let ir = lower_basic();
  let pipeline = item_by_role(&ir["payload"], "pipeline");
  let branch = item_by_role(&pipeline["payload"], "branch");
  let case = item_by_role(&branch["payload"], "case");

  let when = item_by_role(&case["payload"], "when");
  let expr = item_by_role(&when["payload"], "expr");
  assert_eq!(item_by_role(&expr["payload"], "op")["payload"], "eq");

  // Both operands are `$var` references, wrapped in composite `left`/`right`.
  let left = item_by_role(&expr["payload"], "left");
  assert_eq!(item_by_role(&left["payload"], "var")["payload"], "BRANCH");
  let right = item_by_role(&expr["payload"], "right");
  assert_eq!(
    item_by_role(&right["payload"], "var")["payload"],
    "MAIN_BRANCH"
  );

  // The clause body is the `log.info("on main")` call with a positional arg.
  let body_call = item_by_role(&case["payload"], "call");
  assert_eq!(
    item_by_role(&body_call["payload"], "target")["payload"],
    "log.info"
  );
  let args = item_by_role(&body_call["payload"], "args");
  assert_eq!(
    item_by_role(&args["payload"], "positional")["payload"],
    "on main"
  );
}

#[test]
fn sourcemap_has_an_entry_per_statement() {
  let ir = lower_basic();
  let sourcemap = item_by_role(&ir["payload"], "sourcemap");
  let names: Vec<&str> = sourcemap["payload"]
    .as_array()
    .unwrap()
    .iter()
    .map(|node| node["name"].as_str().unwrap())
    .collect();

  assert_eq!(
    names,
    vec![
      "env.MAIN_BRANCH",
      "pipelines.release",
      "pipelines.release.0",
      "pipelines.release.1",
      "pipelines.release.1.0",
    ]
  );
}

#[test]
fn sourcemap_spans_carry_line_column_byte_tuples() {
  let ir = lower_basic();
  let sourcemap = item_by_role(&ir["payload"], "sourcemap");
  let entry = sourcemap["payload"]
    .as_array()
    .unwrap()
    .iter()
    .find(|node| node["name"] == "pipelines.release.0")
    .expect("first-step sourcemap entry");

  assert_eq!(
    item_by_role(&entry["payload"], "source")["payload"],
    "file:basic.ops"
  );
  let span = item_by_role(&entry["payload"], "span");
  // `git.current-branch()` starts at line 8, column 3 (byte unknown -> 0).
  assert_eq!(
    item_by_role(&span["payload"], "start")["payload"],
    serde_json::json!([8, 3, 0])
  );
}
