//! The resolved plan artifact.
//!
//! A [`ResolvedPlan`] is the resolver's output: the dependency graph, the env
//! surface, the safety/skip report, and the entrypoint. It serializes to a
//! stable JSON document — the dumped artifact the emitter and drilling
//! consumers read, and the fixture-comparison surface for resolver tests.

use crate::contract::{PLAN_SCHEMA, PLAN_VERSION};
use crate::env::EnvSurface;
use crate::graph::DependencyGraph;
use crate::safety::SafetyReport;
use serde::Serialize;

/// The resolved plan: everything a downstream emitter needs that the resolver
/// derived from IR + registry.
#[derive(Debug, Clone, Serialize)]
pub struct ResolvedPlan {
  #[serde(rename = "$schema")]
  pub schema: &'static str,
  pub plan_version: &'static str,
  /// The entrypoint pipeline name, if the file pins one.
  #[serde(skip_serializing_if = "Option::is_none")]
  pub entrypoint: Option<String>,
  pub graph: DependencyGraph,
  pub env: EnvSurface,
  pub safety: SafetyReport,
}

impl ResolvedPlan {
  /// Assemble a plan from the resolved sub-reports.
  pub fn new(
    entrypoint: Option<String>,
    graph: DependencyGraph,
    env: EnvSurface,
    safety: SafetyReport,
  ) -> Self {
    Self {
      schema: PLAN_SCHEMA,
      plan_version: PLAN_VERSION,
      entrypoint,
      graph,
      env,
      safety,
    }
  }

  /// Render the plan as a pretty-printed JSON artifact.
  pub fn to_json(&self) -> String {
    serde_json::to_string_pretty(self).expect("resolved plan serializes")
  }
}
