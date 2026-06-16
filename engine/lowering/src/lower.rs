//! AST → IR lowering for the engine's smoke-test slice.
//!
//! Lowers a parsed [`ast::File`] into the canonical `{ role, payload }` IR
//! document from `planning/docs/ir_schema.md`: a `unit`, a user `source`,
//! `import`s, a top-level `entrypoint`, an `env` block, `pipeline`s, and a
//! `sourcemap`. Each statement, env entry, and the pipeline declaration get a
//! sourcemap entry; nodes that need one carry a `source` link to it.
//!
//! Each AST shape has its own intent-named lowering helper, and a [`Lowerer`]
//! threads the file identity and the accumulating sourcemap through the walk.
//! The lowering methods live in per-concern submodules, each adding an
//! `impl Lowerer` block: [`file`] (unit/source/imports), [`env`], [`pipeline`],
//! [`expr`], [`sourcemap`], the [`args`] sub-roles, and the free [`helpers`].

mod args;
mod env;
mod expr;
mod file;
mod helpers;
mod pipeline;
mod sourcemap;

use crate::document::Document;
use crate::ir::{Item, Node};
use ast::File;

use helpers::{basename_of, entrypoint_name, pipelines};

/// Lower a parsed file plus its on-disk path into an IR [`Document`].
///
/// `path` is the path the file was read from; its basename becomes the logical
/// source id (`file:<basename>`). `source` is the original text, embedded into
/// the user `source` node for self-contained diagnostics.
pub fn lower(path: &str, source: &str, file: &File) -> Document {
  Lowerer::new(path, source).lower_file(file)
}

/// Threads file identity and the accumulating sourcemap through the walk.
struct Lowerer {
  /// Logical source id, e.g. `file:basic.ops`.
  source_id: String,
  /// File basename, e.g. `basic.ops`.
  basename: String,
  /// Original source text, embedded in the user `source` node.
  content: String,
  /// Accumulated sourcemap `node` items, in declaration order.
  sourcemap: Vec<Item>,
}

impl Lowerer {
  fn new(path: &str, source: &str) -> Self {
    let basename = basename_of(path);
    Lowerer {
      source_id: format!("file:{basename}"),
      basename,
      content: source.to_string(),
      sourcemap: Vec::new(),
    }
  }

  fn lower_file(mut self, file: &File) -> Document {
    let mut payload = Vec::new();
    payload.push(self.lower_unit().into_item());
    payload.push(self.lower_user_source().into_item());

    payload.extend(self.lower_imports(file));

    if let Some(entrypoint) = entrypoint_name(file) {
      payload.push(Node::string("entrypoint", entrypoint).into_item());
    }

    if let Some(env) = self.lower_env(file) {
      payload.push(env.into_item());
    }

    for pipeline in pipelines(file) {
      payload.push(self.lower_pipeline(pipeline).into_item());
    }

    payload.push(self.lower_sourcemap().into_item());
    Document::new(payload)
  }
}

#[cfg(test)]
mod tests {
  use super::*;
  use crate::ir::{Item, Payload, Scalar};
  use ast::{AstSpan, ImperBlock, PipelineDecl, PipelineMarker, TopLevel, UseDecl, UsePath};

  /// Lower a synthesized AST file with a dummy on-disk path.
  fn lower_file(items: Vec<TopLevel>) -> Document {
    lower("dir/ci.ops", "<source>", &File { items })
  }

  /// The single top-level payload item with the given role.
  fn item(document: &Document, role: &str) -> Node {
    document
      .payload
      .iter()
      .find_map(|item| match item {
        Item::Node(node) if node.role == role => Some(node.clone()),
        _ => None,
      })
      .unwrap_or_else(|| panic!("expected a `{role}` item"))
  }

  /// The child node with the given role inside a composite node.
  fn child(node: &Node, role: &str) -> Node {
    let Some(Payload::Items(items)) = &node.payload else {
      panic!("`{}` is not composite", node.role);
    };
    items
      .iter()
      .find_map(|item| match item {
        Item::Node(node) if node.role == role => Some(node.clone()),
        _ => None,
      })
      .unwrap_or_else(|| panic!("expected child `{role}`"))
  }

  fn leaf_string(node: &Node) -> &str {
    match &node.payload {
      Some(Payload::Leaf(Scalar::String(value))) => value,
      _ => panic!("`{}` is not a string leaf", node.role),
    }
  }

  fn empty_pipeline(name: &str, is_main: bool, markers: Vec<PipelineMarker>) -> PipelineDecl {
    PipelineDecl {
      name: name.to_string(),
      markers,
      is_main,
      block: ImperBlock {
        body: Vec::new(),
        span: AstSpan::dummy(),
      },
      span: AstSpan::dummy(),
    }
  }

  #[test]
  fn unit_id_and_source_use_the_path_basename() {
    let document = lower_file(Vec::new());
    let unit = item(&document, "unit");
    assert_eq!(leaf_string(&child(&unit, "id")), "file:ci.ops");
    assert_eq!(leaf_string(&child(&unit, "path")), "ci.ops");

    let source = item(&document, "source");
    assert_eq!(source.name.as_deref(), Some("file:ci.ops"));
    assert_eq!(leaf_string(&child(&source, "content")), "<source>");
  }

  #[test]
  fn use_with_alias_lowers_to_named_import() {
    let decl = UseDecl {
      path: UsePath {
        segments: vec!["shellops-std".to_string(), "log.ops".to_string()],
        raw: "shellops-std/log.ops".to_string(),
      },
      alias: Some("log".to_string()),
      span: AstSpan::dummy(),
    };
    let document = lower_file(vec![TopLevel::Use(decl)]);
    let import = item(&document, "import");
    assert_eq!(import.name.as_deref(), Some("log"));
    assert_eq!(leaf_string(&import), "shellops-std/log.ops");
  }

  #[test]
  fn use_without_alias_defaults_to_last_segment() {
    let decl = UseDecl {
      path: UsePath {
        segments: vec!["shellops-std".to_string(), "log.ops".to_string()],
        raw: "shellops-std/log.ops".to_string(),
      },
      alias: None,
      span: AstSpan::dummy(),
    };
    let document = lower_file(vec![TopLevel::Use(decl)]);
    let import = item(&document, "import");
    assert_eq!(import.name.as_deref(), Some("log"));
  }

  #[test]
  fn pipeline_markers_lower_to_safety_nodes() {
    let pipeline = empty_pipeline("release", true, vec![PipelineMarker::Remote]);
    let document = lower_file(vec![TopLevel::Pipeline(pipeline)]);
    let pipeline = item(&document, "pipeline");

    // The `main` keyword yields a marker, the `@remote` decorator a safety node.
    let entrypoint = child(&pipeline, "entrypoint");
    assert!(entrypoint.payload.is_none());
    assert_eq!(leaf_string(&child(&pipeline, "safety")), "remote");
  }

  #[test]
  fn non_main_pipeline_has_no_entrypoint_marker() {
    let pipeline = empty_pipeline("lint", false, Vec::new());
    let document = lower_file(vec![TopLevel::Pipeline(pipeline)]);
    let pipeline = item(&document, "pipeline");
    let has_entrypoint = matches!(&pipeline.payload, Some(Payload::Items(items))
      if items.iter().any(|item| matches!(item, Item::Node(n) if n.role == "entrypoint")));
    assert!(!has_entrypoint);

    // A file with no `main` pipeline emits no top-level entrypoint.
    let has_entrypoint_item = document
      .payload
      .iter()
      .any(|item| matches!(item, Item::Node(n) if n.role == "entrypoint"));
    assert!(!has_entrypoint_item);
  }
}
