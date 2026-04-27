use std::path::Path;

use ast;
use errors::{ErrorOrigin, OpXError};

use crate::file::Span;
use crate::lexer::Lexer;
use crate::token::{Kind, Token};

pub struct Parser<'file> {
  lexer: Lexer<'file>,
  current: Token<'file>,
  path: &'file Path,
}

#[derive(Debug, Clone, Copy)]
#[repr(u16)]
enum ParserErrorCode {
  UnexpectedToken = 0x003,
  MissingBlockOpen = 0x00C,
  UnclosedBlock = 0x00D,
  UnclosedCall = 0x00E,
  MissingStatementBreak = 0x00F,
  ExpectedIdentifier = 0x010,
  UnexpectedTopLevelToken = 0x011,
  UnexpectedTopLevelIdent = 0x012,
  UnexpectedBlockToken = 0x013,
}

impl ParserErrorCode {
  fn for_expected(kind: &Kind) -> Self {
    match kind {
      Kind::BraceLeft => Self::MissingBlockOpen,
      Kind::BraceRight => Self::UnclosedBlock,
      Kind::ParenRight => Self::UnclosedCall,
      Kind::Identifier => Self::ExpectedIdentifier,
      _ => Self::UnexpectedToken,
    }
  }

  fn as_u16(self) -> u16 {
    self as u16
  }
}

#[cfg(not(tarpaulin_include))]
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

  /// Skip whitespace and newlines (use between top-level items / block statements).
  fn skip_trivia(&mut self) {
    while matches!(self.kind(), Kind::Whitespace | Kind::Newline) {
      self.advance();
    }
  }

  /// Skip only horizontal whitespace; newlines are preserved as implicit
  /// statement terminators for future grammar extensions.
  fn skip_whitespace(&mut self) {
    while self.at(&Kind::Whitespace) {
      self.advance();
    }
  }

  fn expect(&mut self, kind: &Kind) -> Result<Token<'file>, OpXError<'file>> {
    if self.at(kind) {
      return Ok(self.advance());
    }
    Err(self.syntax_error(
      ParserErrorCode::for_expected(kind),
      &[
        ("expected", &format!("{kind:?}")),
        ("got", &format!("{:?}", self.kind())),
      ],
    ))
  }

  fn assert_at(&self, kind: &Kind, context: &str) -> Result<(), OpXError<'file>> {
    if self.at(kind) {
      return Ok(());
    }
    Err(self.syntax_error(
      ParserErrorCode::ExpectedIdentifier,
      &[
        ("expected", context),
        ("got", &format!("{:?}", self.kind())),
      ],
    ))
  }

  fn syntax_error(&self, code: ParserErrorCode, params: &[(&str, &str)]) -> OpXError<'file> {
    OpXError::from_code(
      code.as_u16(),
      ErrorOrigin::Syntax,
      params,
      self.current.span(),
    )
  }

  fn expect_statement_end(&mut self) -> Result<(), OpXError<'file>> {
    self.skip_whitespace();
    match self.kind() {
      Kind::Newline
      | Kind::BraceRight
      | Kind::EOF
      | Kind::InlineComment
      | Kind::BlockComment
      | Kind::DocComment => Ok(()),
      _ => Err(self.syntax_error(
        ParserErrorCode::MissingStatementBreak,
        &[("got", &format!("{:?}", self.kind()))],
      )),
    }
  }

  fn span_from(&self, start: Span<'file>) -> ast::AstSpan {
    to_ast_span(start, self.current.span())
  }

  pub fn parse_file(&mut self) -> Result<ast::File, OpXError<'file>> {
    let mut items = Vec::new();

    loop {
      self.skip_trivia();
      if self.at_eof() {
        break;
      }
      let item = self.parse_top_level()?;
      if !matches!(&item, ast::TopLevel::Comment(_)) {
        self.expect_statement_end()?;
      }
      items.push(item);
    }

    Ok(ast::File { items })
  }

  fn parse_top_level(&mut self) -> Result<ast::TopLevel, OpXError<'file>> {
    match self.kind() {
      Kind::InlineComment | Kind::BlockComment | Kind::DocComment => {
        Ok(ast::TopLevel::Comment(self.parse_comment()))
      }
      Kind::At => self.parse_at_top_level(),
      Kind::Identifier => self.parse_prefixed_pipeline(),
      _ => Err(self.syntax_error(
        ParserErrorCode::UnexpectedTopLevelToken,
        &[("token", &format!("{:?}", self.kind()))],
      )),
    }
  }

  fn parse_at_top_level(&mut self) -> Result<ast::TopLevel, OpXError<'file>> {
    let start = self.current.span();
    self.advance(); // consume @
    self.skip_whitespace();

    if !self.at(&Kind::Identifier) {
      return Err(self.syntax_error(
        ParserErrorCode::ExpectedIdentifier,
        &[
          ("expected", "identifier after @"),
          ("got", &format!("{:?}", self.kind())),
        ],
      ));
    }

    if self.current.text() == "use" {
      return Ok(ast::TopLevel::Use(self.parse_use(start)?));
    }

    Ok(ast::TopLevel::Pipeline(self.parse_pipeline_decl(
      start,
      Vec::new(),
      false,
    )?))
  }

  fn parse_prefixed_pipeline(&mut self) -> Result<ast::TopLevel, OpXError<'file>> {
    let start = self.current.span();
    let mut markers = Vec::new();
    let mut is_main = false;

    loop {
      if !self.at(&Kind::Identifier) {
        break;
      }

      match self.current.text() {
        "remote" => {
          markers.push(ast::PipelineMarker::Remote);
          self.advance();
          self.skip_whitespace();
        }
        "dangerous" => {
          markers.push(ast::PipelineMarker::Dangerous);
          self.advance();
          self.skip_whitespace();
        }
        "deprecated" => {
          markers.push(ast::PipelineMarker::Deprecated);
          self.advance();
          self.skip_whitespace();
        }
        "main" => {
          is_main = true;
          self.advance();
          self.skip_whitespace();
        }
        _ => break,
      }
    }

    if markers.is_empty() && !is_main {
      return Err(self.syntax_error(
        ParserErrorCode::UnexpectedTopLevelIdent,
        &[("ident", &format!("{:?}", self.current.text()))],
      ));
    }

    self.expect(&Kind::At)?;
    self.skip_whitespace();

    Ok(ast::TopLevel::Pipeline(
      self.parse_pipeline_decl(start, markers, is_main)?,
    ))
  }

  fn parse_use(&mut self, start: Span<'file>) -> Result<ast::UseDecl, OpXError<'file>> {
    self.advance(); // consume "use"
    self.skip_whitespace();

    let path = self.parse_use_path()?;
    self.skip_whitespace();

    let alias = if self.at(&Kind::Identifier) && self.current.text() == "as" {
      self.advance(); // consume "as"
      self.skip_whitespace();
      let alias_tok = self.expect(&Kind::Identifier)?;
      Some(alias_tok.text().to_string())
    } else {
      None
    };

    Ok(ast::UseDecl {
      path,
      alias,
      span: self.span_from(start),
    })
  }

  fn parse_use_path(&mut self) -> Result<ast::UsePath, OpXError<'file>> {
    let mut raw = String::new();
    let mut segments = Vec::new();

    self.parse_use_path_prefix(&mut raw);
    self.parse_initial_use_path_segment(&mut raw, &mut segments)?;
    self.parse_use_path_tail(&mut raw, &mut segments)?;

    Ok(ast::UsePath { segments, raw })
  }

  fn parse_use_path_prefix(&mut self, raw: &mut String) {
    if self.at(&Kind::Dot) {
      raw.push('.');
      self.advance();

      if self.at(&Kind::Slash) {
        raw.push('/');
        self.advance();
      }
    }
  }

  fn parse_initial_use_path_segment(
    &mut self,
    raw: &mut String,
    segments: &mut Vec<String>,
  ) -> Result<(), OpXError<'file>> {
    self.assert_at(&Kind::Identifier, "expected path after @use")?;

    let first = self.advance();
    raw.push_str(first.text());
    segments.push(first.text().to_string());
    Ok(())
  }

  fn parse_use_path_tail(
    &mut self,
    raw: &mut String,
    segments: &mut Vec<String>,
  ) -> Result<(), OpXError<'file>> {
    loop {
      if self.at(&Kind::Dot) {
        if !self.parse_dotted_use_path_segment(raw, segments)? {
          break;
        }
        continue;
      }

      if self.at(&Kind::Slash) {
        self.parse_slashed_use_path_segment(raw, segments)?;
        continue;
      }

      break;
    }

    Ok(())
  }

  fn parse_dotted_use_path_segment(
    &mut self,
    raw: &mut String,
    segments: &mut Vec<String>,
  ) -> Result<bool, OpXError<'file>> {
    raw.push('.');
    self.advance();

    if self.at(&Kind::Identifier) && self.current.text() == "ops" {
      let seg = self.advance();
      raw.push_str(seg.text());
      return Ok(false);
    }

    self.assert_at(&Kind::Identifier, "expected identifier after '.'")?;

    let seg = self.advance();
    raw.push_str(seg.text());
    segments.push(seg.text().to_string());
    Ok(true)
  }

  fn parse_slashed_use_path_segment(
    &mut self,
    raw: &mut String,
    segments: &mut Vec<String>,
  ) -> Result<(), OpXError<'file>> {
    raw.push('/');
    self.advance();

    self.assert_at(&Kind::Identifier, "expected identifier after '/'")?;

    let seg = self.advance();
    raw.push_str(seg.text());
    segments.push(seg.text().to_string());
    Ok(())
  }

  fn parse_pipeline_decl(
    &mut self,
    start: Span<'file>,
    markers: Vec<ast::PipelineMarker>,
    is_main: bool,
  ) -> Result<ast::PipelineDecl, OpXError<'file>> {
    self.assert_at(&Kind::Identifier, "expected block name after @")?;

    let name = self.advance().text().to_string();

    self.skip_trivia();
    let block_start = self.expect(&Kind::BraceLeft)?.span();

    let mut body = Vec::new();
    loop {
      self.skip_trivia();
      if self.at(&Kind::BraceRight) || self.at_eof() {
        break;
      }
      let stmt = self.parse_statement()?;
      if !matches!(&stmt, ast::Statement::Comment(_)) {
        self.expect_statement_end()?;
      }
      body.push(stmt);
    }

    let block_end = self.expect(&Kind::BraceRight)?.span();

    Ok(ast::PipelineDecl {
      name,
      markers,
      is_main,
      block: ast::ImperBlock {
        body,
        span: to_ast_span(block_start, block_end),
      },
      span: to_ast_span(start, block_end),
    })
  }

  fn parse_statement(&mut self) -> Result<ast::Statement, OpXError<'file>> {
    match self.kind() {
      Kind::InlineComment | Kind::BlockComment | Kind::DocComment => {
        Ok(ast::Statement::Comment(self.parse_comment()))
      }
      Kind::Identifier => self.parse_step(),
      _ => Err(self.syntax_error(
        ParserErrorCode::UnexpectedBlockToken,
        &[("token", &format!("{:?}", self.kind()))],
      )),
    }
  }

  fn parse_step(&mut self) -> Result<ast::Statement, OpXError<'file>> {
    let start = self.current.span();
    let mut path = vec![self.advance().text().to_string()];

    while self.at(&Kind::Dot) {
      self.advance();
      let seg = self.expect(&Kind::Identifier)?;
      path.push(seg.text().to_string());
    }

    self.skip_whitespace();
    self.parse_step_invocation()?;
    let (needs, wants, export, name) = self.parse_step_modifiers()?;

    Ok(ast::Statement::Step(ast::Step {
      path,
      needs,
      wants,
      export,
      name,
      span: self.span_from(start),
    }))
  }

  fn parse_step_invocation(&mut self) -> Result<(), OpXError<'file>> {
    self.expect(&Kind::ParenLeft)?;
    let mut paren_depth = 1;

    while paren_depth > 0 {
      match self.kind() {
        Kind::ParenLeft => {
          paren_depth += 1;
          self.advance();
        }
        Kind::ParenRight => {
          paren_depth -= 1;
          self.advance();
        }
        Kind::EOF => {
          return Err(self.syntax_error(
            ParserErrorCode::UnclosedCall,
            &[
              ("expected", "ParenRight"),
              ("got", &format!("{:?}", self.kind())),
            ],
          ));
        }
        _ => {
          self.advance();
        }
      }
    }

    Ok(())
  }

  fn parse_step_modifiers(
    &mut self,
  ) -> Result<
    (
      Vec<ast::NeedRef>,
      Vec<ast::NeedRef>,
      Option<String>,
      Option<String>,
    ),
    OpXError<'file>,
  > {
    let mut needs = Vec::new();
    let mut wants = Vec::new();
    let mut export = None;
    let mut name = None;

    loop {
      self.skip_whitespace();
      if !self.at(&Kind::Identifier) {
        break;
      }

      match self.current.text() {
        "needs" => needs.extend(self.parse_need_modifier()?),
        "wants" => wants.extend(self.parse_need_modifier()?),
        "export" => export = Some(self.parse_named_step_modifier("export name")?),
        "as" => name = Some(self.parse_named_step_modifier("capture name")?),
        _ => break,
      }
    }

    Ok((needs, wants, export, name))
  }

  fn parse_need_modifier(&mut self) -> Result<Vec<ast::NeedRef>, OpXError<'file>> {
    self.advance();
    self.skip_whitespace();
    self.expect(&Kind::BracketLeft)?;

    let mut refs = Vec::new();
    loop {
      self.skip_trivia();
      if self.at(&Kind::BracketRight) {
        self.advance();
        break;
      }

      if self.at_eof() {
        return Err(self.syntax_error(
          ParserErrorCode::UnexpectedToken,
          &[
            ("expected", "BracketRight"),
            ("got", &format!("{:?}", self.kind())),
          ],
        ));
      }

      refs.push(self.parse_need_ref()?);
      self.skip_trivia();
      if self.at(&Kind::Comma) {
        self.advance();
      }
    }

    Ok(refs)
  }

  fn parse_need_ref(&mut self) -> Result<ast::NeedRef, OpXError<'file>> {
    match self.kind() {
      Kind::Dollar => {
        self.advance();
        let name = self.expect(&Kind::Identifier)?;
        Ok(ast::NeedRef::Var(name.text().to_string()))
      }
      Kind::At => {
        self.advance();
        let name = self.expect(&Kind::Identifier)?;
        Ok(ast::NeedRef::Pipeline(name.text().to_string()))
      }
      Kind::Identifier => Ok(ast::NeedRef::Name(self.advance().text().to_string())),
      _ => Err(self.syntax_error(
        ParserErrorCode::ExpectedIdentifier,
        &[
          ("expected", "dependency reference"),
          ("got", &format!("{:?}", self.kind())),
        ],
      )),
    }
  }

  fn parse_named_step_modifier(&mut self, expected: &str) -> Result<String, OpXError<'file>> {
    self.advance();
    self.skip_whitespace();
    let tok = self.expect(&Kind::Identifier).map_err(|_| {
      self.syntax_error(
        ParserErrorCode::ExpectedIdentifier,
        &[
          ("expected", expected),
          ("got", &format!("{:?}", self.kind())),
        ],
      )
    })?;
    Ok(tok.text().to_string())
  }

  fn parse_comment(&mut self) -> ast::Comment {
    let tok = self.advance();
    let kind = match tok.kind() {
      Kind::InlineComment => ast::CommentKind::Inline,
      Kind::BlockComment => ast::CommentKind::Block,
      Kind::DocComment => ast::CommentKind::Doc,
      _ => unreachable!(),
    };
    ast::Comment {
      kind,
      text: tok.text().to_string(),
      span: to_ast_span(tok.span(), tok.span()),
    }
  }
}

fn to_ast_span(start: Span, end: Span) -> ast::AstSpan {
  ast::AstSpan {
    file: start.file().display().to_string(),
    start_line: start.start().line,
    start_col: start.start().column,
    end_line: end.start().line,
    end_col: end.start().column,
  }
}

pub fn parse<'a>(path: &'a Path, source: &'a str) -> Result<ast::File, OpXError<'a>> {
  Parser::new(path, source).parse_file()
}

#[cfg(test)]
mod tests {
  use super::*;
  use ast::{CommentKind, File, NeedRef, PipelineMarker, Statement, TopLevel};
  use std::path::Path;

  fn test_parse(input: &str) -> File {
    parse(Path::new("test.ops"), input).expect("parse failed")
  }

  fn test_parse_err<'a>(input: &'a str) -> OpXError<'a> {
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
  fn use_pipeline_file_suffix_stops_dotted_segments() {
    let file = test_parse("@use std.ops");
    let TopLevel::Use(u) = &file.items[0] else {
      panic!("expected Use");
    };
    assert_eq!(u.path.raw, "std.ops");
    assert_eq!(u.path.segments, vec!["std"]);
    assert!(!u.path.is_pipeline_import());
  }

  #[test]
  fn use_multiple() {
    let file = test_parse("@use git\n@use std.log as log\n@use ./deploy as deploy");
    assert_eq!(file.items.len(), 3);
    for item in &file.items {
      assert!(matches!(item, TopLevel::Use(_)));
    }
  }

  // --- pipelines ---

  #[test]
  fn empty_block() {
    let file = test_parse("@release {}");
    assert_eq!(file.items.len(), 1);
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.name, "release");
    assert!(b.block.body.is_empty());
    assert!(b.markers.is_empty());
    assert!(!b.is_main);
  }

  #[test]
  fn block_with_bare_step() {
    let file = test_parse("@release {\n  git.bump()\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.block.body.len(), 1);
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };
    assert_eq!(s.path, vec!["git", "bump"]);
    assert_eq!(s.qualified_name(), "git.bump");
  }

  #[test]
  fn block_with_multiple_steps() {
    let file = test_parse("@configure {\n  git.config()\n  git.auth()\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.block.body.len(), 2);
  }

  #[test]
  fn block_kebab_case_name() {
    let file = test_parse("@deploy-all {}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.name, "deploy-all");
  }

  #[test]
  fn block_single_segment_step() {
    let file = test_parse("@release {\n  deploy()\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };
    assert_eq!(s.path, vec!["deploy"]);
  }

  #[test]
  fn step_needs_modifier_accepts_commas() {
    let file = test_parse("@release {\n  bash.shellcheck() needs [lint, test]\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(
      s.needs,
      vec![
        NeedRef::Name("lint".to_string()),
        NeedRef::Name("test".to_string())
      ]
    );
    assert!(s.wants.is_empty());
  }

  #[test]
  fn step_needs_modifier_accepts_whitespace_separated_refs() {
    let file = test_parse("@release {\n  bash.shellcheck() needs [lint test]\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(
      s.needs,
      vec![
        NeedRef::Name("lint".to_string()),
        NeedRef::Name("test".to_string())
      ]
    );
  }

  #[test]
  fn step_export_modifier() {
    let file = test_parse("@release {\n  git.bump() export VERSION\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(s.export, Some("VERSION".to_string()));
    assert!(s.name.is_none());
  }

  #[test]
  fn step_as_modifier() {
    let file = test_parse("@release {\n  git.config() as configure\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(s.name, Some("configure".to_string()));
    assert!(s.export.is_none());
  }

  #[test]
  fn step_wants_modifier_accepts_all_need_ref_forms() {
    let file = test_parse("@release {\n  deploy() wants [cache, $VERSION, @remote-deploy]\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(
      s.wants,
      vec![
        NeedRef::Name("cache".to_string()),
        NeedRef::Var("VERSION".to_string()),
        NeedRef::Pipeline("remote-deploy".to_string())
      ]
    );
    assert!(s.needs.is_empty());
  }

  #[test]
  fn step_combined_modifiers() {
    let file =
      test_parse("@release {\n  git.bump() needs [sync] wants [notify] export VERSION as bump\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(s.needs, vec![NeedRef::Name("sync".to_string())]);
    assert_eq!(s.wants, vec![NeedRef::Name("notify".to_string())]);
    assert_eq!(s.export, Some("VERSION".to_string()));
    assert_eq!(s.name, Some("bump".to_string()));
  }

  #[test]
  fn step_multiline_invocation_continues_until_balanced_parens() {
    let file = test_parse(
      "@release {\n  bash.coverage(\n    threshold: 80,\n    nested(call: other())\n  ) needs [lint]\n}",
    );
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(s.path, vec!["bash", "coverage"]);
    assert_eq!(s.needs, vec![NeedRef::Name("lint".to_string())]);
    assert_eq!(b.block.body.len(), 1);
  }

  // --- pipeline markers ---

  #[test]
  fn single_marker_remote() {
    let file = test_parse("remote @deploy {}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.markers, vec![PipelineMarker::Remote]);
    assert_eq!(b.name, "deploy");
  }

  #[test]
  fn multiple_markers() {
    let file = test_parse("remote dangerous @deploy {}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(
      b.markers,
      vec![PipelineMarker::Remote, PipelineMarker::Dangerous]
    );
  }

  #[test]
  fn deprecated_marker() {
    let file = test_parse("deprecated @old-flow {}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.markers, vec![PipelineMarker::Deprecated]);
    assert_eq!(b.name, "old-flow");
  }

  // --- main keyword ---

  #[test]
  fn main_block() {
    let file = test_parse("main @ship {\n  release()\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert!(b.is_main);
    assert_eq!(b.name, "ship");
    assert_eq!(b.block.body.len(), 1);
  }

  #[test]
  fn main_with_markers() {
    let file = test_parse("remote main @deploy {}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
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
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.block.body.len(), 2);
    assert!(matches!(&b.block.body[0], Statement::Comment(_)));
    assert!(matches!(&b.block.body[1], Statement::Step(_)));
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
    assert!(matches!(&file.items[3], TopLevel::Pipeline(_)));
    assert!(matches!(&file.items[4], TopLevel::Pipeline(_)));
  }

  // --- newline termination ---

  #[test]
  fn single_step_inline_block() {
    let file = test_parse("@release { git.bump() }");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.block.body.len(), 1);
  }

  #[test]
  fn step_followed_by_inline_comment() {
    let file = test_parse("@release {\n  git.bump() # do the bump\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    assert_eq!(b.block.body.len(), 2);
    assert!(matches!(&b.block.body[0], Statement::Step(_)));
    assert!(matches!(&b.block.body[1], Statement::Comment(_)));
  }

  #[test]
  fn error_two_steps_same_line() {
    let err = test_parse_err("@release {\n  git.bump() git.tag()\n}");
    assert_eq!(err.key.as_str(), "missing-statement-break");
    assert_eq!(err.code.to_string(), "E00F");
    assert!(err.help.contains("own line"));
  }

  #[test]
  fn error_two_uses_same_line() {
    let err = test_parse_err("@use git @use std.log");
    assert_eq!(err.key.as_str(), "missing-statement-break");
    assert!(err.help.contains("own line"));
  }

  #[test]
  fn error_two_blocks_same_line() {
    let err = test_parse_err("@release {} @configure {}");
    assert_eq!(err.key.as_str(), "missing-statement-break");
    assert!(err.help.contains("own line"));
  }

  // --- error cases ---

  #[test]
  fn error_missing_brace() {
    let err = test_parse_err("@release");
    assert_eq!(err.key.as_str(), "missing-block-open");
    assert_eq!(err.code.to_string(), "E00C");
    assert!(err.help.contains("missing `{`"));
  }

  #[test]
  fn error_missing_paren_close() {
    let err = test_parse_err("@release {\n  git.bump(\n}");
    assert_eq!(err.key.as_str(), "unclosed-call");
    assert_eq!(err.code.to_string(), "E00E");
    assert!(err.help.contains("argument list"));
  }

  #[test]
  fn error_unexpected_top_level_token() {
    let err = test_parse_err("42");
    assert_eq!(err.key.as_str(), "unexpected-top-level-ident");
    assert_eq!(err.code.to_string(), "E012");
    assert!(err.help.contains("not recognized"));
  }

  #[test]
  fn error_at_without_name() {
    let err = test_parse_err("@ {}");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
    assert!(err.help.contains("After `@`"));
  }

  #[test]
  fn error_unexpected_top_level_symbol() {
    let err = test_parse_err("$");
    assert_eq!(err.key.as_str(), "unexpected-top-level-token");
    assert_eq!(err.code.to_string(), "E011");
  }

  #[test]
  fn error_missing_block_close() {
    let err = test_parse_err("@release {");
    assert_eq!(err.key.as_str(), "unclosed-block");
    assert_eq!(err.code.to_string(), "E00D");
  }

  #[test]
  fn error_marker_requires_at_before_pipeline_name() {
    let err = test_parse_err("remote deploy {}");
    assert_eq!(err.key.as_str(), "unexpected-token");
    assert_eq!(err.code.to_string(), "E003");
  }

  #[test]
  fn error_use_requires_path() {
    let err = test_parse_err("@use");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
  }

  #[test]
  fn error_use_requires_identifier_after_dot() {
    let err = test_parse_err("@use std.");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
  }

  #[test]
  fn error_use_requires_identifier_after_slash() {
    let err = test_parse_err("@use ./");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
  }

  #[test]
  fn error_step_requires_identifier_after_dot() {
    let err = test_parse_err("@release { git.() }");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
  }

  #[test]
  fn error_step_requires_call_open() {
    let err = test_parse_err("@release { git.bump }");
    assert_eq!(err.key.as_str(), "unexpected-token");
    assert_eq!(err.code.to_string(), "E003");
  }

  #[test]
  fn error_unexpected_block_token() {
    let err = test_parse_err("@release { @ }");
    assert_eq!(err.key.as_str(), "unexpected-block-token");
    assert_eq!(err.code.to_string(), "E013");
  }

  #[test]
  fn helper_expect_reports_each_specific_missing_token_code() {
    let cases = [
      (Kind::BraceLeft, "E00C"),
      (Kind::BraceRight, "E00D"),
      (Kind::ParenRight, "E00E"),
      (Kind::Identifier, "E010"),
      (Kind::At, "E003"),
    ];

    for (kind, code) in cases {
      let mut parser = Parser::new(Path::new("test.ops"), "$");
      let err = parser.expect(&kind).expect_err("expected helper error");
      assert_eq!(err.code.to_string(), code);
    }
  }

  #[test]
  fn helper_assert_at_reports_contextual_identifier_error() {
    let parser = Parser::new(Path::new("test.ops"), "$");
    let err = parser
      .assert_at(&Kind::Identifier, "expected helper identifier")
      .expect_err("expected helper error");

    assert_eq!(err.key.as_str(), "expected-identifier");
    assert!(err.message.contains("expected helper identifier"));
  }

  #[test]
  fn helper_expect_statement_end_accepts_all_terminators() {
    let cases = ["\n", "}", "", "# comment", "## doc ##", "### block ###"];

    for source in cases {
      let mut parser = Parser::new(Path::new("test.ops"), source);
      parser
        .expect_statement_end()
        .expect("terminator should be accepted");
    }
  }
}
