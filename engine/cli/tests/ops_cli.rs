use std::fs;
use std::path::PathBuf;
use std::process::{Command, Output};

fn ops(args: &[&str]) -> Output {
  Command::new(env!("CARGO_BIN_EXE_ops"))
    .args(args)
    .output()
    .expect("ops should run")
}

fn temp_opx_file(name: &str, source: &str) -> PathBuf {
  let path = std::env::temp_dir().join(format!("opx-cli-{name}-{}.opx", std::process::id()));
  fs::write(&path, source).expect("test opx file should be written");
  path
}

#[test]
fn parse_command_prints_ast_for_valid_file() {
  let path = temp_opx_file("parse-valid", "@release {}\n");
  let output = ops(&["parse", path.to_str().expect("path should be utf8")]);

  fs::remove_file(path).expect("test opx file should be removed");
  assert!(output.status.success());

  let stdout = String::from_utf8_lossy(&output.stdout);
  assert!(stdout.contains("Pipeline"));
  assert!(stdout.contains("release"));
}

#[test]
fn parse_command_prints_json_diagnostic_for_invalid_file() {
  let path = temp_opx_file("parse-invalid", "@release {\n");
  let output = ops(&[
    "--json",
    "parse",
    path.to_str().expect("path should be utf8"),
  ]);

  fs::remove_file(path).expect("test opx file should be removed");
  assert!(!output.status.success());

  let stdout = String::from_utf8_lossy(&output.stdout);
  assert!(stdout.contains("\"code\": \"E00D\""));
  assert!(stdout.contains("\"key\": \"unclosed-block\""));
}

#[test]
fn compile_command_emits_ir_json_for_valid_file() {
  let path = temp_opx_file("compile-valid", "main @release {}\n");
  let output = ops(&[path.to_str().expect("path should be utf8")]);

  fs::remove_file(path).expect("test opx file should be removed");
  assert!(output.status.success());

  let stdout = String::from_utf8_lossy(&output.stdout);
  let ir: serde_json::Value =
    serde_json::from_str(&stdout).expect("compile output should be IR JSON");
  assert_eq!(ir["$schema"], "shellops-ir");
  assert_eq!(ir["ir_version"], "1.0");
  assert_eq!(ir["role"], "file");

  // The lowered file carries the `release` pipeline and names it as the
  // top-level entrypoint.
  let payload = ir["payload"].as_array().expect("payload is an array");
  let entrypoint = payload
    .iter()
    .find(|item| item["role"] == "entrypoint")
    .expect("top-level entrypoint");
  assert_eq!(entrypoint["payload"], "release");
}

#[test]
fn compile_command_prints_rendered_diagnostic_for_invalid_file() {
  let path = temp_opx_file("compile-invalid", "@release {\n");
  let output = ops(&[path.to_str().expect("path should be utf8")]);

  fs::remove_file(path).expect("test opx file should be removed");
  assert!(!output.status.success());

  let stderr = String::from_utf8_lossy(&output.stderr);
  assert!(stderr.contains("error"));
  assert!(stderr.contains("E00D"));
  assert!(stderr.contains("unclosed-block"));
}

#[test]
fn parse_command_reports_missing_file() {
  let output = ops(&["parse", "/tmp/opx-cli-missing-file.opx"]);

  assert!(!output.status.success());
  let stderr = String::from_utf8_lossy(&output.stderr);
  assert!(stderr.contains("error reading /tmp/opx-cli-missing-file.opx"));
}

#[test]
fn compile_command_reports_missing_file() {
  let output = ops(&["/tmp/opx-cli-missing-file.opx"]);

  assert!(!output.status.success());
  let stderr = String::from_utf8_lossy(&output.stderr);
  assert!(stderr.contains("error reading /tmp/opx-cli-missing-file.opx"));
}
