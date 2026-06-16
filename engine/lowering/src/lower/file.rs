//! Lowering of file-level structure: the `unit`, the user `source`, and
//! `@use` imports.

use crate::ir::{Item, Node};
use ast::{File, TopLevel, UseDecl};

use super::Lowerer;
use super::helpers::import_default_alias;

impl Lowerer {
  /// The `unit` node: the lowered file's logical id and path.
  pub(super) fn lower_unit(&self) -> Node {
    Node::composite(
      "unit",
      vec![
        Node::string("id", self.source_id.clone()).into_item(),
        Node::string("path", self.basename.clone()).into_item(),
      ],
    )
  }

  /// The user `source` node, with embedded content for self-contained
  /// diagnostics (the user-authored `.ops` always embeds content here).
  pub(super) fn lower_user_source(&self) -> Node {
    Node::named(
      "source",
      self.source_id.clone(),
      vec![
        Node::string("origin", "user").into_item(),
        Node::string("path", self.basename.clone()).into_item(),
        Node::string("content", self.content.clone()).into_item(),
      ],
    )
  }

  /// Lower every `@use` import to an `import` node.
  pub(super) fn lower_imports(&self, file: &File) -> Vec<Item> {
    file
      .items
      .iter()
      .filter_map(|item| match item {
        TopLevel::Use(decl) => Some(self.lower_import(decl).into_item()),
        _ => None,
      })
      .collect()
  }

  /// One `@use` import: `{ role: "import", name: <alias>, payload: <path> }`.
  /// The alias defaults to the path's last segment when none is written.
  fn lower_import(&self, decl: &UseDecl) -> Node {
    let alias = decl
      .alias
      .clone()
      .unwrap_or_else(|| import_default_alias(decl));
    Node::named_string("import", alias, decl.path.raw.clone())
  }
}
