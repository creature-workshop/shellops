//! Resolver diagnostics.
//!
//! The resolver consumes already-lowered IR as JSON and has no borrowed source
//! text to tie an [`errors::OpXError`] lifetime to. It therefore builds the
//! owned [`errors::Diagnostic`] wire format directly — the same shape the CLI
//! emits under `--json` and the shell renderer consumes for display. Each
//! constructor here is a named resolver concern (missing need, cycle, unknown
//! target) so call sites read as intent and the catalog of resolver failures
//! stays in one place.

use errors::{Diagnostic, Severity};
use serde_json::json;

/// A `dependency`-origin diagnostic carrying a resolver context blob.
///
/// The resolver has no source span to attach (IR is consumed as JSON), so
/// `location` stays `None`; `context` carries the structured detail callers
/// inspect instead. Public code `e000` marks these as engine-internal until a
/// resolver catalog range is allocated.
fn dependency_diagnostic(
  severity: Severity,
  key: &str,
  message: String,
  context: serde_json::Value,
) -> Diagnostic {
  Diagnostic {
    severity,
    code: "e000".to_owned(),
    key: key.to_owned(),
    message,
    help: None,
    origin: Some("dependency".to_owned()),
    location: None,
    context,
    stack: Vec::new(),
  }
}

/// A `dependency`-origin error diagnostic with a resolver context blob.
fn dependency_error(key: &str, message: String, context: serde_json::Value) -> Diagnostic {
  dependency_diagnostic(Severity::Error, key, message, context)
}

/// A `dependency`-origin warning diagnostic with a resolver context blob.
fn dependency_warning(key: &str, message: String, context: serde_json::Value) -> Diagnostic {
  dependency_diagnostic(Severity::Warn, key, message, context)
}

/// A hard `need` references a pipeline or var that does not resolve.
pub fn missing_dependency(consumer: &str, dependency: &str, kind: &str) -> Diagnostic {
  dependency_error(
    "missing-dependency",
    format!("`{consumer}` needs `{dependency}` which does not resolve"),
    json!({ "consumer": consumer, "dependency": dependency, "kind": kind }),
  )
}

/// The dependency graph contains a cycle; the payload is the offending loop.
pub fn dependency_cycle(cycle: &[String]) -> Diagnostic {
  dependency_error(
    "dependency-cycle",
    format!("circular dependency: {}", cycle.join(" -> ")),
    json!({ "cycle": cycle }),
  )
}

/// A `call` names an operation that is neither a same-file pipeline nor a
/// registered op.
pub fn unknown_target(consumer: &str, target: &str) -> Diagnostic {
  dependency_error(
    "unknown-call-target",
    format!("`{consumer}` calls `{target}` which is not a known pipeline or registered op"),
    json!({ "consumer": consumer, "target": target }),
  )
}

/// Two top-level pipelines share a name.
pub fn duplicate_pipeline(name: &str) -> Diagnostic {
  dependency_error(
    "duplicate-pipeline",
    format!("pipeline `{name}` is declared more than once"),
    json!({ "pipeline": name }),
  )
}

/// Two consumed ops declare the same env key with conflicting defaults/types,
/// so the author must disambiguate in `env = {}`.
pub fn env_key_conflict(key: &str, sources: &[String]) -> Diagnostic {
  dependency_error(
    "env-key-conflict",
    format!(
      "env key `{key}` is defined by multiple sources ({}); disambiguate it in env = {{}}",
      sources.join(", ")
    ),
    json!({ "key": key, "sources": sources }),
  )
}

/// A `var`-need resolves to nothing that exports or declares it. This is a
/// warning at the slice scope: the env surface or an exporting call may supply
/// it in a fuller resolve, so it should not block the plan dump.
pub fn unresolved_var(consumer: &str, var: &str) -> Diagnostic {
  dependency_warning(
    "unresolved-var",
    format!("`{consumer}` references var `{var}` with no env constant or exporting step"),
    json!({ "consumer": consumer, "var": var }),
  )
}

/// A call site invokes a `deprecated` op or pipeline.
pub fn deprecated_call(consumer: &str, target: &str) -> Diagnostic {
  dependency_warning(
    "deprecated-call",
    format!("`{consumer}` calls deprecated target `{target}`"),
    json!({ "consumer": consumer, "target": target }),
  )
}

#[cfg(test)]
mod tests {
  use super::*;

  #[test]
  fn missing_dependency_carries_context() {
    let diagnostic = missing_dependency("deploy", "build", "pipeline");

    assert_eq!(diagnostic.severity, Severity::Error);
    assert_eq!(diagnostic.key, "missing-dependency");
    assert_eq!(diagnostic.origin.as_deref(), Some("dependency"));
    assert_eq!(diagnostic.context["dependency"], json!("build"));
  }

  #[test]
  fn cycle_message_lists_the_loop() {
    let diagnostic = dependency_cycle(&["a".to_owned(), "b".to_owned(), "a".to_owned()]);
    assert!(diagnostic.message.contains("a -> b -> a"));
  }

  #[test]
  fn unresolved_var_is_a_warning() {
    let diagnostic = unresolved_var("deploy", "VERSION");
    assert_eq!(diagnostic.severity, Severity::Warn);
  }
}
