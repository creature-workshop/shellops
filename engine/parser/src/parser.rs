use std::path::Path;

use ast::{
  AstSpan, Comment, CommentKind, File, ImperBlock, PipelineMarker, Statement, Step, TopLevel,
  UseDecl, UsePath,
};

use crate::file::Span;
use crate::lexer::Lexer;
use crate::token::{Kind, Token};

pub struct Parser<'file> {
  lexer: Lexer<'file>,
  current: Token<'file>,
  path: &'file Path,
}

#[derive(Debug)]
pub struct ParseError {
  pub message: String,
  pub line: usize,
  pub column: usize,
}

impl std::fmt::Display for ParseError {
  fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
    write!(f, "{}:{}: {}", self.line, self.column, self.message)
  }
}

impl std::error::Error for ParseError {}

impl<'file> Parser<'file> {
  pub fn new(path: &'file Path, source: &'file str) -> Self {
    let mut lexer = Lexer::new(path, source);
    let current = lexer.next();
    Self {
      lexer,
      current,
      path,
    }
  }

  fn advance(&mut self) -> Token<'file> {
    let prev = std::mem::replace(&mut self.current, self.lexer.next());
    prev
  }

  fn kind(&self) -> &Kind {
    self.current.kind()
  }

  fn at(&self, kind: &Kind) -> bool {
    self.current.kind() == kind
  }

  fn at_eof(&self) -> bool {
    self.at(&Kind::EOF)
  }

  fn skip_trivia(&mut self) {
    while matches!(self.kind(), Kind::Whitespace | Kind::Newline) {
      self.advance();
    }
  }

  fn expect(&mut self, kind: &Kind) -> Result<Token<'file>, ParseError> {
    if self.at(kind) {
      return Ok(self.advance());
    }
    Err(self.error(format!("expected {kind:?}, got {:?}", self.kind())))
  }

  fn error(&self, message: String) -> ParseError {
    let pos = self.current.span().start();
    ParseError {
      message,
      line: pos.line,
      column: pos.column,
    }
  }

  fn span_from(&self, start: Span<'file>) -> AstSpan {
    to_ast_span(start, self.current.span())
  }

  pub fn parse_file(&mut self) -> Result<File, ParseError> {
    let mut items = Vec::new();

    loop {
      self.skip_trivia();
      if self.at_eof() {
        break;
      }
      items.push(self.parse_top_level()?);
    }

    Ok(File { items })
  }

  fn parse_top_level(&mut self) -> Result<TopLevel, ParseError> {
    match self.kind() {
      Kind::InlineComment | Kind::BlockComment | Kind::DocComment => {
        Ok(TopLevel::Comment(self.parse_comment()))
      }
      Kind::At => self.parse_at_top_level(),
      Kind::Identifier => self.parse_marker_or_main_block(),
      _ => Err(self.error(format!("unexpected token {:?} at top level", self.kind()))),
    }
  }

  fn parse_at_top_level(&mut self) -> Result<TopLevel, ParseError> {
    let start = self.current.span();
    self.advance(); // consume @
    self.skip_trivia();

    if !self.at(&Kind::Identifier) {
      return Err(self.error("expected identifier after @".into()));
    }

    if self.current.text() == "use" {
      return Ok(TopLevel::Use(self.parse_use(start)?));
    }

    Ok(TopLevel::ImperBlock(self.parse_imper_block(
      start,
      Vec::new(),
      false,
    )?))
  }

  fn parse_marker_or_main_block(&mut self) -> Result<TopLevel, ParseError> {
    let start = self.current.span();
    let mut markers = Vec::new();
    let mut is_main = false;

    loop {
      if !self.at(&Kind::Identifier) {
        break;
      }

      match self.current.text() {
        "remote" => {
          markers.push(PipelineMarker::Remote);
          self.advance();
          self.skip_trivia();
        }
        "dangerous" => {
          markers.push(PipelineMarker::Dangerous);
          self.advance();
          self.skip_trivia();
        }
        "deprecated" => {
          markers.push(PipelineMarker::Deprecated);
          self.advance();
          self.skip_trivia();
        }
        "main" => {
          is_main = true;
          self.advance();
          self.skip_trivia();
        }
        _ => break,
      }
    }

    if markers.is_empty() && !is_main {
      return Err(self.error(format!(
        "unexpected identifier {:?} at top level",
        self.current.text()
      )));
    }

    self.expect(&Kind::At)?;
    self.skip_trivia();

    Ok(TopLevel::ImperBlock(
      self.parse_imper_block(start, markers, is_main)?,
    ))
  }

  fn parse_use(&mut self, start: Span<'file>) -> Result<UseDecl, ParseError> {
    self.advance(); // consume "use"
    self.skip_trivia();

    let path = self.parse_use_path()?;
    self.skip_trivia();

    let alias = if self.at(&Kind::Identifier) && self.current.text() == "as" {
      self.advance(); // consume "as"
      self.skip_trivia();
      let alias_tok = self.expect(&Kind::Identifier)?;
      Some(alias_tok.text().to_string())
    } else {
      None
    };

    Ok(UseDecl {
      path,
      alias,
      span: self.span_from(start),
    })
  }

  fn parse_use_path(&mut self) -> Result<UsePath, ParseError> {
    let mut raw = String::new();
    let mut segments = Vec::new();

    if self.at(&Kind::Dot) {
      raw.push('.');
      self.advance();

      if self.at(&Kind::Slash) {
        raw.push('/');
        self.advance();
      }
    }

    if !self.at(&Kind::Identifier) {
      return Err(self.error("expected path after @use".into()));
    }

    let first = self.advance();
    raw.push_str(first.text());
    segments.push(first.text().to_string());

    loop {
      if self.at(&Kind::Dot) {
        raw.push('.');
        self.advance();

        if self.at(&Kind::Identifier) && self.current.text() == "ops" {
          let seg = self.advance();
          raw.push_str(seg.text());
          break;
        }

        if !self.at(&Kind::Identifier) {
          return Err(self.error("expected identifier after '.'".into()));
        }

        let seg = self.advance();
        raw.push_str(seg.text());
        segments.push(seg.text().to_string());
        continue;
      }

      if self.at(&Kind::Slash) {
        raw.push('/');
        self.advance();

        if !self.at(&Kind::Identifier) {
          return Err(self.error("expected identifier after '/'".into()));
        }

        let seg = self.advance();
        raw.push_str(seg.text());
        segments.push(seg.text().to_string());
        continue;
      }

      break;
    }

    Ok(UsePath { segments, raw })
  }

  fn parse_imper_block(
    &mut self,
    start: Span<'file>,
    markers: Vec<PipelineMarker>,
    is_main: bool,
  ) -> Result<ImperBlock, ParseError> {
    if !self.at(&Kind::Identifier) {
      return Err(self.error("expected block name after @".into()));
    }

    let name = self.advance().text().to_string();

    self.skip_trivia();
    self.expect(&Kind::BraceLeft)?;

    let mut body = Vec::new();
    loop {
      self.skip_trivia();
      if self.at(&Kind::BraceRight) || self.at_eof() {
        break;
      }
      body.push(self.parse_statement()?);
    }

    self.expect(&Kind::BraceRight)?;

    Ok(ImperBlock {
      name,
      markers,
      is_main,
      body,
      span: self.span_from(start),
    })
  }

  fn parse_statement(&mut self) -> Result<Statement, ParseError> {
    match self.kind() {
      Kind::InlineComment | Kind::BlockComment | Kind::DocComment => {
        Ok(Statement::Comment(self.parse_comment()))
      }
      Kind::Identifier => self.parse_step(),
      _ => Err(self.error(format!("unexpected token {:?} in block body", self.kind()))),
    }
  }

  fn parse_step(&mut self) -> Result<Statement, ParseError> {
    let start = self.current.span();
    let mut path = vec![self.advance().text().to_string()];

    while self.at(&Kind::Dot) {
      self.advance();
      let seg = self.expect(&Kind::Identifier)?;
      path.push(seg.text().to_string());
    }

    self.skip_trivia();
    self.expect(&Kind::ParenLeft)?;
    self.skip_trivia();
    self.expect(&Kind::ParenRight)?;

    Ok(Statement::Step(Step {
      path,
      span: self.span_from(start),
    }))
  }

  fn parse_comment(&mut self) -> Comment {
    let tok = self.advance();
    let kind = match tok.kind() {
      Kind::InlineComment => CommentKind::Inline,
      Kind::BlockComment => CommentKind::Block,
      Kind::DocComment => CommentKind::Doc,
      _ => unreachable!(),
    };
    Comment {
      kind,
      text: tok.text().to_string(),
      span: to_ast_span(tok.span(), tok.span()),
    }
  }
}

fn to_ast_span(start: Span, end: Span) -> AstSpan {
  AstSpan {
    file: start.file().display().to_string(),
    start_line: start.start().line,
    start_col: start.start().column,
    end_line: end.start().line,
    end_col: end.start().column,
  }
}

pub fn parse(path: &Path, source: &str) -> Result<File, ParseError> {
  Parser::new(path, source).parse_file()
}

#[cfg(test)]
mod tests {
  use super::*;
  use std::path::Path;

  fn test_parse(input: &str) -> File {
    parse(Path::new("test.ops"), input).expect("parse failed")
  }

  fn test_parse_err(input: &str) -> ParseError {
    parse(Path::new("test.ops"), input).expect_err("expected parse error")
  }

  // --- empty file ---

  #[test]
  fn empty_file() {
    let file = test_parse("");
    assert!(file.items.is_empty());
  }

  #[test]
  fn whitespace_only_file() {
    let file = test_parse("  \n\n  \n");
    assert!(file.items.is_empty());
  }

  // --- @use declarations ---

  #[test]
  fn use_simple() {
    let file = test_parse("@use git");
    assert_eq!(file.items.len(), 1);
    let TopLevel::Use(u) = &file.items[0] else {
      panic!("expected Use");
    };
    assert_eq!(u.path.raw, "git");
    assert_eq!(u.path.segments, vec!["git"]);
    assert!(u.alias.is_none());
  }

  #[test]
  fn use_dotted() {
    let file = test_parse("@use std.log");
    let TopLevel::Use(u) = &file.items[0] else {
      panic!("expected Use");
    };
    assert_eq!(u.path.raw, "std.log");
    assert_eq!(u.path.segments, vec!["std", "log"]);
    assert!(!u.path.is_pipeline_import());
  }

  #[test]
  fn use_with_alias() {
    let file = test_parse("@use std.log as log");
    let TopLevel::Use(u) = &file.items[0] else {
      panic!("expected Use");
    };
    assert_eq!(u.path.raw, "std.log");
    assert_eq!(u.alias, Some("log".to_string()));
  }

  #[test]
  fn use_pipeline_path() {
    let file = test_parse("@use ./deploy as deploy");
    let TopLevel::Use(u) = &file.items[0] else {
      panic!("expected Use");
    };
    assert_eq!(u.path.raw, "./deploy");
    assert!(u.path.is_pipeline_import());
    assert_eq!(u.alias, Some("deploy".to_string()));
  }

  #[test]
  fn use_deep_pipeline_path() {
    let file = test_parse("@use .forgejo/workflows/validation");
    let TopLevel::Use(u) = &file.items[0] else {
      panic!("expected Use");
    };
    assert_eq!(u.path.raw, ".forgejo/workflows/validation");
    assert!(u.path.is_pipeline_import());
    assert_eq!(u.path.segments, vec!["forgejo", "workflows", "validation"]);
  }

  #[test]
  fn use_multiple() {
    let file = test_parse("@use git\n@use std.log as log\n@use ./deploy as deploy");
    assert_eq!(file.items.len(), 3);
    for item in &file.items {
      assert!(matches!(item, TopLevel::Use(_)));
    }
  }

  // --- imperative blocks ---

  #[test]
  fn empty_block() {
    let file = test_parse("@release {}");
    assert_eq!(file.items.len(), 1);
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.name, "release");
    assert!(b.body.is_empty());
    assert!(b.markers.is_empty());
    assert!(!b.is_main);
  }

  #[test]
  fn block_with_bare_step() {
    let file = test_parse("@release {\n  git.bump()\n}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.body.len(), 1);
    let Statement::Step(s) = &b.body[0] else {
      panic!("expected Step");
    };
    assert_eq!(s.path, vec!["git", "bump"]);
    assert_eq!(s.qualified_name(), "git.bump");
  }

  #[test]
  fn block_with_multiple_steps() {
    let file = test_parse("@configure {\n  git.config()\n  git.auth()\n}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.body.len(), 2);
  }

  #[test]
  fn block_kebab_case_name() {
    let file = test_parse("@deploy-all {}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.name, "deploy-all");
  }

  #[test]
  fn block_single_segment_step() {
    let file = test_parse("@release {\n  deploy()\n}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    let Statement::Step(s) = &b.body[0] else {
      panic!("expected Step");
    };
    assert_eq!(s.path, vec!["deploy"]);
  }

  // --- pipeline markers ---

  #[test]
  fn single_marker_remote() {
    let file = test_parse("remote @deploy {}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.markers, vec![PipelineMarker::Remote]);
    assert_eq!(b.name, "deploy");
  }

  #[test]
  fn multiple_markers() {
    let file = test_parse("remote dangerous @deploy {}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(
      b.markers,
      vec![PipelineMarker::Remote, PipelineMarker::Dangerous]
    );
  }

  #[test]
  fn deprecated_marker() {
    let file = test_parse("deprecated @old-flow {}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.markers, vec![PipelineMarker::Deprecated]);
    assert_eq!(b.name, "old-flow");
  }

  // --- main keyword ---

  #[test]
  fn main_block() {
    let file = test_parse("main @ship {\n  release()\n}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert!(b.is_main);
    assert_eq!(b.name, "ship");
    assert_eq!(b.body.len(), 1);
  }

  #[test]
  fn main_with_markers() {
    let file = test_parse("remote main @deploy {}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert!(b.is_main);
    assert_eq!(b.markers, vec![PipelineMarker::Remote]);
  }

  // --- comments ---

  #[test]
  fn top_level_inline_comment() {
    let file = test_parse("# this is a comment");
    assert_eq!(file.items.len(), 1);
    let TopLevel::Comment(c) = &file.items[0] else {
      panic!("expected Comment");
    };
    assert_eq!(c.kind, CommentKind::Inline);
  }

  #[test]
  fn top_level_doc_comment() {
    let file = test_parse("## doc content ##");
    let TopLevel::Comment(c) = &file.items[0] else {
      panic!("expected Comment");
    };
    assert_eq!(c.kind, CommentKind::Doc);
  }

  #[test]
  fn top_level_block_comment() {
    let file = test_parse("### block content ###");
    let TopLevel::Comment(c) = &file.items[0] else {
      panic!("expected Comment");
    };
    assert_eq!(c.kind, CommentKind::Block);
  }

  #[test]
  fn comment_inside_block() {
    let file = test_parse("@release {\n  # step comment\n  git.bump()\n}");
    let TopLevel::ImperBlock(b) = &file.items[0] else {
      panic!("expected ImperBlock");
    };
    assert_eq!(b.body.len(), 2);
    assert!(matches!(&b.body[0], Statement::Comment(_)));
    assert!(matches!(&b.body[1], Statement::Step(_)));
  }

  // --- mixed file ---

  #[test]
  fn mixed_file() {
    let input = "\
@use git
@use std.log as log

# Pipeline definition

@configure {
  git.config()
  git.auth()
}

main @ship {
  release()
  deploy()
}
";
    let file = test_parse(input);
    assert_eq!(file.items.len(), 5);
    assert!(matches!(&file.items[0], TopLevel::Use(_)));
    assert!(matches!(&file.items[1], TopLevel::Use(_)));
    assert!(matches!(&file.items[2], TopLevel::Comment(_)));
    assert!(matches!(&file.items[3], TopLevel::ImperBlock(_)));
    assert!(matches!(&file.items[4], TopLevel::ImperBlock(_)));
  }

  // --- error cases ---

  #[test]
  fn error_missing_brace() {
    let err = test_parse_err("@release");
    assert!(err.message.contains("expected BraceLeft"));
  }

  #[test]
  fn error_missing_paren_close() {
    let err = test_parse_err("@release {\n  git.bump(\n}");
    assert!(err.message.contains("expected ParenRight"));
  }

  #[test]
  fn error_unexpected_top_level_token() {
    let err = test_parse_err("42");
    assert!(err.message.contains("unexpected"));
  }

  #[test]
  fn error_at_without_name() {
    let err = test_parse_err("@ {}");
    assert!(err.message.contains("expected identifier after @"));
  }
}
