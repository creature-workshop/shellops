#![allow(dead_code)]

#[derive(Debug, Clone)]
pub struct File {
  pub items: Vec<TopLevel>,
}

#[derive(Debug, Clone)]
pub enum TopLevel {
  Use(UseDecl),
  Pipeline(PipelineDecl),
  Comment(Comment),
}

#[derive(Debug, Clone)]
pub struct UseDecl {
  pub path: UsePath,
  pub alias: Option<String>,
  pub span: AstSpan,
}

#[derive(Debug, Clone)]
pub struct UsePath {
  pub segments: Vec<String>,
  pub raw: String,
}

impl UsePath {
  pub fn is_pipeline_import(&self) -> bool {
    self.raw.contains('/')
  }
}

#[derive(Debug, Clone)]
pub struct PipelineDecl {
  pub name: String,
  pub markers: Vec<PipelineMarker>,
  pub is_main: bool,
  pub block: ImperBlock,
  pub span: AstSpan,
}

#[derive(Debug, Clone, PartialEq)]
pub enum PipelineMarker {
  Remote,
  Dangerous,
  Deprecated,
}

#[derive(Debug, Clone)]
pub struct ImperBlock {
  pub body: Vec<Statement>,
  pub span: AstSpan,
}

#[derive(Debug, Clone)]
pub enum Statement {
  Step(Step),
  Comment(Comment),
}

#[derive(Debug, Clone)]
pub struct Step {
  pub path: Vec<String>,
  pub needs: Vec<NeedRef>,
  pub wants: Vec<NeedRef>,
  pub export: Option<String>,
  pub name: Option<String>,
  pub span: AstSpan,
}

impl Step {
  pub fn qualified_name(&self) -> String {
    self.path.join(".")
  }
}

#[derive(Debug, Clone, PartialEq)]
pub enum NeedRef {
  Var(String),
  Pipeline(String),
  Name(String),
}

#[derive(Debug, Clone)]
pub struct Comment {
  pub kind: CommentKind,
  pub text: String,
  pub span: AstSpan,
}

#[derive(Debug, Clone, PartialEq)]
pub enum CommentKind {
  Inline,
  Block,
  Doc,
}

#[derive(Debug, Clone)]
pub struct AstSpan {
  pub file: String,
  pub start_line: usize,
  pub start_col: usize,
  pub end_line: usize,
  pub end_col: usize,
}
