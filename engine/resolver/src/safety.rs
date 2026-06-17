//! Transitive safety and skip-target computation.
//!
//! Safety markers (`remote`, `dangerous`, `deprecated`) come from two sources:
//! a pipeline's own `safety` decorators, and the registry safety flags of the
//! ops it calls. `remote` and `dangerous` are *gating* — without the matching
//! `--allow-*` opt-in the work is skipped, not failed — and they propagate
//! transitively along hard dependency edges. `deprecated` only warns.
//!
//! For each gating marker the resolver emits a skip target: the gate (marker +
//! required flag) plus the exports it propagates to, mirroring the resolved
//! graph `skip` metadata in `ir/dependency-and-safety.md`.

use crate::graph::DependencyGraph;
use crate::ir::{IrFile, IrNode};
use crate::registry::Registry;
use serde::Serialize;
use std::collections::{BTreeMap, BTreeSet};

/// Gating safety markers, in the order skip targets are emitted.
const GATING_MARKERS: [&str; 2] = ["dangerous", "remote"];

/// The CLI opt-in flag that satisfies a gating marker.
fn allow_flag(marker: &str) -> String {
  format!("allow-{marker}")
}

/// The safety profile resolved for one pipeline.
#[derive(Debug, Clone, Serialize)]
pub struct PipelineSafety {
  pub pipeline: String,
  /// Gating + advisory markers after transitive folding, sorted and deduped.
  pub markers: Vec<String>,
  /// Skip gates derived from this pipeline's gating markers.
  pub skips: Vec<SkipTarget>,
}

/// One skip decision: a gate that, when its opt-in flag is missing, skips work
/// and propagates the skip to the named exports.
#[derive(Debug, Clone, Serialize)]
pub struct SkipTarget {
  /// The gating marker that triggers the skip (`remote` / `dangerous`).
  pub safety: String,
  /// The `--allow-*` flag that suppresses the skip.
  pub flag: String,
  /// Export names that become skipped when the gate fires.
  pub propagates_to: Vec<String>,
}

/// The resolved safety picture across all pipelines.
#[derive(Debug, Clone, Default, Serialize)]
pub struct SafetyReport {
  pub pipelines: Vec<PipelineSafety>,
}

/// Compute transitive safety and skip targets for every pipeline.
pub fn build(file: &IrFile, registry: &Registry, graph: &DependencyGraph) -> SafetyReport {
  let direct = direct_markers(file, registry);
  let exports = pipeline_exports(file);
  let transitive = fold_transitive(graph, &direct);

  let pipelines = graph
    .nodes
    .iter()
    .map(|node| {
      let markers = transitive.get(&node.pipeline).cloned().unwrap_or_default();
      let skips = skip_targets(&markers, exports.get(&node.pipeline));
      PipelineSafety {
        pipeline: node.pipeline.clone(),
        markers: sorted(&markers),
        skips,
      }
    })
    .collect();

  SafetyReport { pipelines }
}

/// The markers a pipeline carries directly: its own `safety` decorators plus
/// the safety flags of every op it calls.
fn direct_markers(file: &IrFile, registry: &Registry) -> BTreeMap<String, BTreeSet<String>> {
  let mut markers: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();

  for pipeline in file.pipelines() {
    let Some(name) = pipeline.name.clone() else {
      continue;
    };
    let set = markers.entry(name).or_default();
    collect_decorator_markers(&pipeline, set);
    collect_call_markers(&pipeline, registry, set);
  }

  markers
}

/// Fold a pipeline's own `safety` decorator payloads into its marker set.
fn collect_decorator_markers(pipeline: &IrNode, set: &mut BTreeSet<String>) {
  for safety in pipeline.find_all("safety") {
    if let Some(marker) = safety.payload_str() {
      set.insert(marker.to_owned());
    }
  }
}

/// Fold the registry safety flags of a pipeline's call targets into its set.
fn collect_call_markers(pipeline: &IrNode, registry: &Registry, set: &mut BTreeSet<String>) {
  for target in call_targets(pipeline) {
    if let Some(op) = registry.op(&target) {
      for marker in &op.safety {
        set.insert(marker.clone());
      }
    }
  }
}

/// Every `target` named by a `call` in a pipeline body, including nested
/// block-op bodies.
fn call_targets(pipeline: &IrNode) -> Vec<String> {
  let mut targets = Vec::new();
  collect_call_targets(pipeline, &mut targets);
  targets
}

/// Recursively gather call targets, descending into block-op bodies.
fn collect_call_targets(node: &IrNode, targets: &mut Vec<String>) {
  for call in node.find_all("call") {
    if let Some(target) = call.child_str("target") {
      targets.push(target);
    }
    collect_call_targets(&call, targets);
  }
}

/// The export names produced by each pipeline (skip-propagation surface).
fn pipeline_exports(file: &IrFile) -> BTreeMap<String, Vec<String>> {
  let mut exports = BTreeMap::new();

  for pipeline in file.pipelines() {
    let Some(name) = pipeline.name.clone() else {
      continue;
    };
    exports.insert(name, collect_exports(&pipeline));
  }

  exports
}

/// Gather `export` payloads from a pipeline's calls, descending into blocks.
fn collect_exports(node: &IrNode) -> Vec<String> {
  let mut exports = Vec::new();
  for call in node.find_all("call") {
    if let Some(name) = call.child_str("export") {
      exports.push(name);
    }
    exports.extend(collect_exports(&call));
  }
  exports
}

/// Propagate gating markers along hard dependency edges until stable.
///
/// A pipeline inherits the gating markers of every pipeline it needs, because
/// running it implies running its prerequisites. `deprecated` is advisory and
/// does not propagate. Fixed-point iteration handles chains of any depth.
fn fold_transitive(
  graph: &DependencyGraph,
  direct: &BTreeMap<String, BTreeSet<String>>,
) -> BTreeMap<String, BTreeSet<String>> {
  let mut resolved = direct.clone();
  let needs = hard_needs(graph);

  let mut changed = true;
  while changed {
    changed = false;
    for (pipeline, dependencies) in &needs {
      let inherited = inherited_gating_markers(dependencies, &resolved);
      let set = resolved.entry(pipeline.clone()).or_default();
      for marker in inherited {
        if set.insert(marker) {
          changed = true;
        }
      }
    }
  }

  resolved
}

/// The hard pipeline-need edges, keyed by needer.
fn hard_needs(graph: &DependencyGraph) -> BTreeMap<String, Vec<String>> {
  graph
    .nodes
    .iter()
    .map(|node| {
      let needs = node
        .needs
        .iter()
        .filter_map(|dep| match dep {
          crate::graph::DepRef::Pipeline(name) => Some(name.clone()),
          _ => None,
        })
        .collect();
      (node.pipeline.clone(), needs)
    })
    .collect()
}

/// The gating markers a pipeline inherits from its dependencies.
fn inherited_gating_markers(
  dependencies: &[String],
  resolved: &BTreeMap<String, BTreeSet<String>>,
) -> BTreeSet<String> {
  let mut inherited = BTreeSet::new();
  for dependency in dependencies {
    if let Some(markers) = resolved.get(dependency) {
      for marker in markers {
        if is_gating(marker) {
          inherited.insert(marker.clone());
        }
      }
    }
  }
  inherited
}

/// Build skip targets for a pipeline's gating markers.
fn skip_targets(markers: &BTreeSet<String>, exports: Option<&Vec<String>>) -> Vec<SkipTarget> {
  let propagates_to = exports.cloned().unwrap_or_default();
  GATING_MARKERS
    .iter()
    .filter(|marker| markers.contains(**marker))
    .map(|marker| SkipTarget {
      safety: (*marker).to_owned(),
      flag: allow_flag(marker),
      propagates_to: propagates_to.clone(),
    })
    .collect()
}

/// Whether a marker is gating (skips without opt-in) rather than advisory.
fn is_gating(marker: &str) -> bool {
  GATING_MARKERS.contains(&marker)
}

/// A sorted, deduplicated vector view of a marker set.
fn sorted(markers: &BTreeSet<String>) -> Vec<String> {
  markers.iter().cloned().collect()
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::graph;
  use crate::ir::{IrFile, IrNode};

  fn file(json: serde_json::Value) -> IrFile {
    IrFile::from_node(IrNode {
      role: "file".to_owned(),
      name: None,
      payload: json,
    })
  }

  fn registry_with_remote_op() -> Registry {
    Registry::from_json(r#"{ "ops": { "infra.deploy": { "safety": ["remote"] } } }"#)
      .expect("registry parses")
  }

  #[test]
  fn direct_safety_marker_yields_skip_target() {
    let ir = file(serde_json::json!([{
      "role": "pipeline",
      "name": "deploy",
      "payload": [
        { "role": "safety", "payload": "remote" },
        { "role": "call", "payload": [
          { "role": "target", "payload": "x" },
          { "role": "export", "payload": "URL" }
        ]}
      ]
    }]));
    let (g, _) = graph::build(&ir);
    let report = build(&ir, &Registry::default(), &g);

    let deploy = &report.pipelines[0];
    assert_eq!(deploy.markers, vec!["remote".to_owned()]);
    assert_eq!(deploy.skips.len(), 1);
    assert_eq!(deploy.skips[0].flag, "allow-remote");
    assert_eq!(deploy.skips[0].propagates_to, vec!["URL".to_owned()]);
  }

  #[test]
  fn registry_op_safety_flows_into_caller() {
    let ir = file(serde_json::json!([{
      "role": "pipeline",
      "name": "release",
      "payload": [{ "role": "call", "payload": [{ "role": "target", "payload": "infra.deploy" }] }]
    }]));
    let (g, _) = graph::build(&ir);
    let report = build(&ir, &registry_with_remote_op(), &g);

    assert_eq!(report.pipelines[0].markers, vec!["remote".to_owned()]);
  }

  #[test]
  fn safety_is_transitive_through_needs() {
    let ir = file(serde_json::json!([
      {
        "role": "pipeline",
        "name": "top",
        "payload": [{ "role": "need", "payload": [{ "role": "pipeline", "payload": "base" }] }]
      },
      {
        "role": "pipeline",
        "name": "base",
        "payload": [{ "role": "safety", "payload": "dangerous" }]
      }
    ]));
    let (g, _) = graph::build(&ir);
    let report = build(&ir, &Registry::default(), &g);

    let top = report
      .pipelines
      .iter()
      .find(|p| p.pipeline == "top")
      .unwrap();
    assert!(top.markers.contains(&"dangerous".to_owned()));
  }

  #[test]
  fn deprecated_does_not_gate_or_propagate() {
    let ir = file(serde_json::json!([
      {
        "role": "pipeline",
        "name": "top",
        "payload": [{ "role": "need", "payload": [{ "role": "pipeline", "payload": "old" }] }]
      },
      {
        "role": "pipeline",
        "name": "old",
        "payload": [{ "role": "safety", "payload": "deprecated" }]
      }
    ]));
    let (g, _) = graph::build(&ir);
    let report = build(&ir, &Registry::default(), &g);

    let top = report
      .pipelines
      .iter()
      .find(|p| p.pipeline == "top")
      .unwrap();
    assert!(!top.markers.contains(&"deprecated".to_owned()));
    let old = report
      .pipelines
      .iter()
      .find(|p| p.pipeline == "old")
      .unwrap();
    assert!(old.skips.is_empty());
  }
}
