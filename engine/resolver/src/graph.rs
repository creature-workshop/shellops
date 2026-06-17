//! The dependency graph built from pipeline `need` / `want` decorators.
//!
//! Each pipeline becomes a graph node. Hard (`need`) and soft (`want`) edges
//! point at the pipelines a node depends on. The resolver detects cycles,
//! reports `need` edges that resolve to no pipeline as missing dependencies,
//! and produces a topological order over the hard edges so the emitter can
//! dispatch prerequisites before dependents.
//!
//! `var` refs inside `need` / `want` are dependency-on-value, not
//! dependency-on-pipeline; they are surfaced separately (see `deps.rs`) and do
//! not contribute graph edges between pipelines.

use crate::error;
use crate::ir::{IrFile, IrNode};
use errors::Diagnostic;
use serde::Serialize;
use std::collections::{BTreeMap, BTreeSet};

/// One reference inside a `need` / `want` payload.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(tag = "kind", content = "name", rename_all = "lowercase")]
pub enum DepRef {
  /// A dependency on another pipeline.
  Pipeline(String),
  /// A dependency on an exported/env value.
  Var(String),
  /// A dependency on a named step's completion.
  Step(String),
}

impl DepRef {
  /// Decode the single child of a `need` / `want` payload entry.
  fn from_node(node: &IrNode) -> Option<Self> {
    let name = node.payload_str()?.to_owned();
    match node.role.as_str() {
      "pipeline" => Some(DepRef::Pipeline(name)),
      "var" => Some(DepRef::Var(name)),
      "step" => Some(DepRef::Step(name)),
      _ => None,
    }
  }
}

/// One node in the resolved dependency graph: a pipeline plus its decorators.
#[derive(Debug, Clone, Serialize)]
pub struct GraphNode {
  /// Graph-qualified name, e.g. `pipelines.deploy`.
  pub name: String,
  /// The bare pipeline name.
  pub pipeline: String,
  /// Whether this pipeline is the file entrypoint.
  pub entrypoint: bool,
  /// Hard dependencies declared directly on the pipeline.
  pub needs: Vec<DepRef>,
  /// Soft dependencies declared directly on the pipeline.
  pub wants: Vec<DepRef>,
}

/// The whole dependency graph plus a topological order over hard edges.
#[derive(Debug, Clone, Serialize)]
pub struct DependencyGraph {
  pub nodes: Vec<GraphNode>,
  /// Pipeline names in dependency-first order (a need before its needer).
  /// Empty when a cycle prevents a total order.
  pub topo_order: Vec<String>,
}

/// Build the dependency graph for a file's pipelines.
///
/// Returns the graph plus any diagnostics: duplicate pipelines, `need` edges
/// pointing at undeclared pipelines, and dependency cycles.
pub fn build(file: &IrFile) -> (DependencyGraph, Vec<Diagnostic>) {
  let mut diagnostics = Vec::new();
  let nodes = collect_nodes(file, &mut diagnostics);
  let pipeline_names = node_name_set(&nodes);

  report_missing_pipeline_needs(&nodes, &pipeline_names, &mut diagnostics);

  let edges = hard_pipeline_edges(&nodes, &pipeline_names);
  let topo_order = topo_sort(&nodes, &edges, &mut diagnostics);

  (DependencyGraph { nodes, topo_order }, diagnostics)
}

/// Decode each pipeline into a [`GraphNode`], reporting duplicate names.
fn collect_nodes(file: &IrFile, diagnostics: &mut Vec<Diagnostic>) -> Vec<GraphNode> {
  let mut seen = BTreeSet::new();
  let mut nodes = Vec::new();

  for pipeline in file.pipelines() {
    let Some(name) = pipeline.name.clone() else {
      continue;
    };

    if !seen.insert(name.clone()) {
      diagnostics.push(error::duplicate_pipeline(&name));
      continue;
    }

    nodes.push(node_from_pipeline(&name, &pipeline));
  }

  nodes
}

/// Build one graph node from a pipeline IR item.
fn node_from_pipeline(name: &str, pipeline: &IrNode) -> GraphNode {
  GraphNode {
    name: format!("pipelines.{name}"),
    pipeline: name.to_owned(),
    entrypoint: pipeline.has_role("entrypoint"),
    needs: dep_refs(pipeline, "need"),
    wants: dep_refs(pipeline, "want"),
  }
}

/// Collect every [`DepRef`] across a pipeline's decorators of the given role.
fn dep_refs(pipeline: &IrNode, role: &str) -> Vec<DepRef> {
  pipeline
    .find_all(role)
    .iter()
    .flat_map(|decorator| decorator.children())
    .filter_map(|child| DepRef::from_node(&child))
    .collect()
}

/// The set of declared pipeline names for resolving `pipeline` deps.
fn node_name_set(nodes: &[GraphNode]) -> BTreeSet<String> {
  nodes.iter().map(|node| node.pipeline.clone()).collect()
}

/// Report every hard `need` whose `pipeline` ref names no declared pipeline.
fn report_missing_pipeline_needs(
  nodes: &[GraphNode],
  pipeline_names: &BTreeSet<String>,
  diagnostics: &mut Vec<Diagnostic>,
) {
  for node in nodes {
    for need in &node.needs {
      if let DepRef::Pipeline(target) = need
        && !pipeline_names.contains(target)
      {
        diagnostics.push(error::missing_dependency(
          &node.pipeline,
          target,
          "pipeline",
        ));
      }
    }
  }
}

/// The hard pipeline-to-pipeline edges (the adjacency map for topo sort).
///
/// Only resolvable `pipeline` needs become edges; unresolved needs are already
/// reported and dropped so the topo sort operates on a closed graph.
fn hard_pipeline_edges(
  nodes: &[GraphNode],
  pipeline_names: &BTreeSet<String>,
) -> BTreeMap<String, Vec<String>> {
  let mut edges: BTreeMap<String, Vec<String>> = BTreeMap::new();

  for node in nodes {
    let dependencies = edges.entry(node.pipeline.clone()).or_default();
    for need in &node.needs {
      if let DepRef::Pipeline(target) = need
        && pipeline_names.contains(target)
      {
        dependencies.push(target.clone());
      }
    }
  }

  edges
}

/// Kahn's algorithm over the hard edges, producing a dependency-first order.
///
/// A node's needs are emitted before the node itself. If a cycle leaves nodes
/// unscheduled, the offending loop is reported and an empty order is returned.
fn topo_sort(
  nodes: &[GraphNode],
  edges: &BTreeMap<String, Vec<String>>,
  diagnostics: &mut Vec<Diagnostic>,
) -> Vec<String> {
  let mut indegree = indegree_map(nodes, edges);
  let dependents = dependents_map(edges);
  let mut ready = ready_queue(&indegree);
  let mut order = Vec::new();

  while let Some(name) = ready.pop() {
    order.push(name.clone());
    for dependent in dependents.get(&name).into_iter().flatten() {
      let remaining = indegree.entry(dependent.clone()).or_insert(0);
      *remaining = remaining.saturating_sub(1);
      if *remaining == 0 {
        ready.push(dependent.clone());
      }
    }
  }

  if order.len() == nodes.len() {
    return order;
  }

  let cycle = find_cycle(edges, &order);
  diagnostics.push(error::dependency_cycle(&cycle));
  Vec::new()
}

/// Indegree = number of needs each node has (edges point need → needer here as
/// "needer depends on need", so indegree counts a node's own dependencies).
fn indegree_map(
  nodes: &[GraphNode],
  edges: &BTreeMap<String, Vec<String>>,
) -> BTreeMap<String, usize> {
  let mut indegree = BTreeMap::new();
  for node in nodes {
    let count = edges.get(&node.pipeline).map_or(0, Vec::len);
    indegree.insert(node.pipeline.clone(), count);
  }
  indegree
}

/// Reverse adjacency: for each need, the pipelines that depend on it.
fn dependents_map(edges: &BTreeMap<String, Vec<String>>) -> BTreeMap<String, Vec<String>> {
  let mut dependents: BTreeMap<String, Vec<String>> = BTreeMap::new();
  for (needer, needs) in edges {
    for need in needs {
      dependents
        .entry(need.clone())
        .or_default()
        .push(needer.clone());
    }
  }
  dependents
}

/// The initial set of nodes with no outstanding dependencies.
///
/// Sorted descending so `pop` yields a stable ascending emission order.
fn ready_queue(indegree: &BTreeMap<String, usize>) -> Vec<String> {
  let mut ready: Vec<String> = indegree
    .iter()
    .filter(|(_, count)| **count == 0)
    .map(|(name, _)| name.clone())
    .collect();
  ready.sort();
  ready.reverse();
  ready
}

/// Recover one cycle from the nodes the topo sort could not schedule.
///
/// Walks hard edges from an unscheduled node until a name repeats; the slice
/// between the two occurrences is the loop. Returned for diagnostics only.
fn find_cycle(edges: &BTreeMap<String, Vec<String>>, scheduled: &[String]) -> Vec<String> {
  let scheduled: BTreeSet<&String> = scheduled.iter().collect();
  let start = edges
    .keys()
    .find(|name| !scheduled.contains(*name))
    .cloned()
    .unwrap_or_default();

  let mut path = Vec::new();
  let mut current = start;
  loop {
    if let Some(at) = path.iter().position(|name| name == &current) {
      let mut cycle = path[at..].to_vec();
      cycle.push(current);
      return cycle;
    }
    path.push(current.clone());
    let Some(next) = edges.get(&current).and_then(|needs| needs.first()).cloned() else {
      return path;
    };
    current = next;
  }
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::ir::IrFile;

  fn file(json: serde_json::Value) -> IrFile {
    IrFile::from_node(crate::ir::IrNode {
      role: "file".to_owned(),
      name: None,
      payload: json,
    })
  }

  fn pipeline(name: &str, needs: &[&str]) -> serde_json::Value {
    let need_refs: Vec<serde_json::Value> = needs
      .iter()
      .map(|target| serde_json::json!({ "role": "pipeline", "payload": target }))
      .collect();
    serde_json::json!({
      "role": "pipeline",
      "name": name,
      "payload": [{ "role": "need", "payload": need_refs }]
    })
  }

  #[test]
  fn topo_order_places_needs_before_needers() {
    let ir = file(serde_json::json!([
      pipeline("deploy", &["build"]),
      pipeline("build", &[]),
    ]));

    let (graph, diagnostics) = build(&ir);

    assert!(diagnostics.is_empty());
    let build_at = graph.topo_order.iter().position(|n| n == "build").unwrap();
    let deploy_at = graph.topo_order.iter().position(|n| n == "deploy").unwrap();
    assert!(build_at < deploy_at);
  }

  #[test]
  fn missing_pipeline_need_is_reported() {
    let ir = file(serde_json::json!([pipeline("deploy", &["ghost"])]));

    let (_, diagnostics) = build(&ir);

    assert!(diagnostics.iter().any(|d| d.key == "missing-dependency"));
  }

  #[test]
  fn cycle_is_detected() {
    let ir = file(serde_json::json!([
      pipeline("a", &["b"]),
      pipeline("b", &["a"]),
    ]));

    let (graph, diagnostics) = build(&ir);

    assert!(diagnostics.iter().any(|d| d.key == "dependency-cycle"));
    assert!(graph.topo_order.is_empty());
  }

  #[test]
  fn duplicate_pipeline_is_reported() {
    let ir = file(serde_json::json!([pipeline("a", &[]), pipeline("a", &[]),]));

    let (_, diagnostics) = build(&ir);

    assert!(diagnostics.iter().any(|d| d.key == "duplicate-pipeline"));
  }

  #[test]
  fn var_needs_do_not_create_pipeline_edges() {
    let ir = file(serde_json::json!([{
      "role": "pipeline",
      "name": "deploy",
      "payload": [{ "role": "need", "payload": [{ "role": "var", "payload": "TOKEN" }] }]
    }]));

    let (graph, diagnostics) = build(&ir);

    assert!(diagnostics.is_empty());
    assert_eq!(graph.nodes[0].needs, vec![DepRef::Var("TOKEN".to_owned())]);
    assert_eq!(graph.topo_order, vec!["deploy".to_owned()]);
  }
}
