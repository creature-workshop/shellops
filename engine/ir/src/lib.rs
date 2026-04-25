#![allow(dead_code)]

use std::collections::HashMap;

use serde::Serialize;
use serde_json::{self, Value};

use ast::{self, TopLevel};

#[derive(Debug, Clone, Serialize)]
pub struct IrFile {
  #[serde(rename = "$schema")]
  pub schema: String,

  #[serde(rename = "_uses_ops")]
  pub uses_ops: Vec<String>,

  #[serde(rename = "_uses_pipelines")]
  pub uses_pipelines: Vec<String>,

  #[serde(rename = "_main", skip_serializing_if = "Option::is_none")]
  pub main: Option<String>,

  #[serde(flatten)]
  pub groups: HashMap<String, Vec<IrStep>>,
}

#[derive(Debug, Clone)]
pub enum IrStep {
  Bare(String),
}

impl Serialize for IrStep {
  fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
    match self {
      IrStep::Bare(name) => serializer.serialize_str(name),
    }
  }
}

impl IrFile {
  pub fn to_json(&self) -> Result<String, serde_json::Error> {
    serde_json::to_string_pretty(self)
  }

  pub fn to_value(&self) -> Result<Value, serde_json::Error> {
    serde_json::to_value(self)
  }
}

pub fn lower(file: &ast::File) -> IrFile {
  let mut uses_ops = Vec::new();
  let mut uses_pipelines = Vec::new();
  let mut main = None;
  let mut groups: HashMap<String, Vec<IrStep>> = HashMap::new();

  for item in &file.items {
    match item {
      TopLevel::Use(u) => {
        let raw = &u.path.raw;
        if u.path.is_pipeline_import() {
          uses_pipelines.push(raw.clone());
        } else {
          uses_ops.push(raw.clone());
        }
      }
      TopLevel::ImperBlock(b) => {
        if b.is_main {
          main = Some(b.name.clone());
        }

        let steps: Vec<IrStep> = b
          .body
          .iter()
          .filter_map(|stmt| match stmt {
            ast::Statement::Step(s) => Some(IrStep::Bare(s.qualified_name())),
            ast::Statement::Comment(_) => None,
          })
          .collect();

        groups.insert(b.name.clone(), steps);
      }
      TopLevel::Comment(_) => {}
    }
  }

  IrFile {
    schema: "ir-v1".to_string(),
    uses_ops,
    uses_pipelines,
    main,
    groups,
  }
}

#[cfg(test)]
mod tests {
  use super::*;
  use serde_json::json;

  fn make_use(raw: &str) -> ast::UseDecl {
    ast::UseDecl {
      path: ast::UsePath {
        segments: raw.split('.').map(|s| s.to_string()).collect(),
        raw: raw.to_string(),
      },
      alias: None,
      span: test_span(),
    }
  }

  fn make_block(name: &str, is_main: bool, steps: Vec<&str>) -> ast::ImperBlock {
    ast::ImperBlock {
      name: name.to_string(),
      markers: Vec::new(),
      is_main,
      body: steps
        .into_iter()
        .map(|s| {
          ast::Statement::Step(ast::Step {
            path: s.split('.').map(|p| p.to_string()).collect(),
            span: test_span(),
          })
        })
        .collect(),
      span: test_span(),
    }
  }

  fn test_span() -> ast::AstSpan {
    ast::AstSpan {
      file: "test.ops".to_string(),
      start_line: 1,
      start_col: 1,
      end_line: 1,
      end_col: 1,
    }
  }

  #[test]
  fn uses_ops_classification() {
    let file = ast::File {
      items: vec![TopLevel::Use(make_use("std.log"))],
    };
    let ir = lower(&file);
    assert_eq!(ir.uses_ops, vec!["std.log"]);
    assert!(ir.uses_pipelines.is_empty());
  }

  #[test]
  fn uses_pipelines_classification() {
    let file = ast::File {
      items: vec![TopLevel::Use(ast::UseDecl {
        path: ast::UsePath {
          segments: vec!["deploy".to_string()],
          raw: "./deploy".to_string(),
        },
        alias: Some("deploy".to_string()),
        span: test_span(),
      })],
    };
    let ir = lower(&file);
    assert!(ir.uses_ops.is_empty());
    assert_eq!(ir.uses_pipelines, vec!["./deploy"]);
  }

  #[test]
  fn group_with_bare_steps() {
    let file = ast::File {
      items: vec![TopLevel::ImperBlock(make_block(
        "release",
        false,
        vec!["git.bump", "git.tag"],
      ))],
    };
    let ir = lower(&file);
    let group = ir.groups.get("release").expect("missing group");
    assert_eq!(group.len(), 2);

    let json = ir.to_json().unwrap();
    assert!(json.contains("\"git.bump\""));
    assert!(json.contains("\"git.tag\""));
  }

  #[test]
  fn main_field_set() {
    let file = ast::File {
      items: vec![TopLevel::ImperBlock(make_block("ship", true, vec![]))],
    };
    let ir = lower(&file);
    assert_eq!(ir.main, Some("ship".to_string()));
  }

  #[test]
  fn main_field_absent() {
    let file = ast::File {
      items: vec![TopLevel::ImperBlock(make_block(
        "release",
        false,
        vec!["deploy"],
      ))],
    };
    let ir = lower(&file);
    assert!(ir.main.is_none());

    let json = ir.to_json().unwrap();
    assert!(!json.contains("_main"));
  }

  #[test]
  fn schema_field() {
    let file = ast::File { items: vec![] };
    let ir = lower(&file);
    assert_eq!(ir.schema, "ir-v1");
  }

  #[test]
  fn comments_are_skipped_in_groups() {
    let file = ast::File {
      items: vec![TopLevel::ImperBlock(ast::ImperBlock {
        name: "release".to_string(),
        markers: Vec::new(),
        is_main: false,
        body: vec![
          ast::Statement::Comment(ast::Comment {
            kind: ast::CommentKind::Inline,
            text: "do the thing".to_string(),
            span: test_span(),
          }),
          ast::Statement::Step(ast::Step {
            path: vec!["git".to_string(), "bump".to_string()],
            span: test_span(),
          }),
        ],
        span: test_span(),
      })],
    };
    let ir = lower(&file);
    let group = ir.groups.get("release").unwrap();
    assert_eq!(group.len(), 1);
  }

  #[test]
  fn full_roundtrip_json() {
    let file = ast::File {
      items: vec![
        TopLevel::Use(make_use("git")),
        TopLevel::Use(ast::UseDecl {
          path: ast::UsePath {
            segments: vec!["deploy".to_string()],
            raw: "./deploy".to_string(),
          },
          alias: Some("deploy".to_string()),
          span: test_span(),
        }),
        TopLevel::ImperBlock(make_block(
          "configure",
          false,
          vec!["git.config", "git.auth"],
        )),
        TopLevel::ImperBlock(make_block("ship", true, vec!["release", "deploy"])),
      ],
    };

    let ir = lower(&file);
    let val = ir.to_value().unwrap();

    assert_eq!(val["$schema"], "ir-v1");
    assert_eq!(val["_uses_ops"], json!(["git"]));
    assert_eq!(val["_uses_pipelines"], json!(["./deploy"]));
    assert_eq!(val["_main"], "ship");
    assert_eq!(val["configure"], json!(["git.config", "git.auth"]));
    assert_eq!(val["ship"], json!(["release", "deploy"]));
  }
}
