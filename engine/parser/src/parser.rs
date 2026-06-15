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
      Kind::Identifier if self.current.text() == "env" => self.parse_env_block(),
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

  /// Top-level `env = { @<type> NAME: <default>, ... }` block.
  fn parse_env_block(&mut self) -> Result<ast::TopLevel, OpXError<'file>> {
    let start = self.current.span();
    self.advance(); // consume "env"
    self.skip_whitespace();

    self.expect(&Kind::Equals)?;
    self.skip_trivia();
    self.expect(&Kind::BraceLeft)?;

    let mut entries = Vec::new();
    loop {
      self.skip_trivia();
      if self.at(&Kind::BraceRight) {
        self.advance();
        break;
      }

      if self.at_eof() {
        return Err(self.syntax_error(
          ParserErrorCode::UnclosedBlock,
          &[
            ("expected", "BraceRight"),
            ("got", &format!("{:?}", self.kind())),
          ],
        ));
      }

      entries.push(self.parse_env_entry()?);
      self.expect_env_entry_end()?;
    }

    Ok(ast::TopLevel::Env(ast::EnvBlock {
      entries,
      span: self.span_from(start),
    }))
  }

  /// Env defaults are literals (grammar `EnvDefault`), not expressions:
  /// `$var` refs are rejected so the accepted surface stays inside the spec.
  /// Number, bool, and list defaults arrive with their tiers.
  fn parse_env_default(&mut self) -> Result<ast::Expr, OpXError<'file>> {
    match self.kind() {
      Kind::StringLit => self.parse_string_expr(),
      _ => Err(self.syntax_error(
        ParserErrorCode::ExpectedIdentifier,
        &[
          ("expected", "literal default"),
          ("got", &format!("{:?}", self.kind())),
        ],
      )),
    }
  }

  /// Entries end with a comma, a newline, or the closing brace — the env
  /// block's analogue of `expect_statement_end`.
  fn expect_env_entry_end(&mut self) -> Result<(), OpXError<'file>> {
    self.skip_whitespace();
    match self.kind() {
      Kind::Comma => {
        self.advance();
        Ok(())
      }
      Kind::Newline | Kind::BraceRight | Kind::EOF => Ok(()),
      _ => Err(self.syntax_error(
        ParserErrorCode::MissingStatementBreak,
        &[("got", &format!("{:?}", self.kind()))],
      )),
    }
  }

  fn parse_env_entry(&mut self) -> Result<ast::EnvEntry, OpXError<'file>> {
    let start = self.current.span();
    self.expect(&Kind::At)?;

    self.assert_at(&Kind::Identifier, "expected type after @")?;
    let ty = self.advance().text().to_string();
    self.skip_whitespace();

    self.assert_at(&Kind::Identifier, "expected env entry name")?;
    let name = self.advance().text().to_string();
    self.skip_whitespace();

    let default = if self.at(&Kind::Colon) {
      self.advance();
      self.skip_whitespace();
      Some(self.parse_env_default()?)
    } else {
      None
    };

    Ok(ast::EnvEntry {
      name,
      ty,
      default,
      span: self.span_from(start),
    })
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
    let block = self.parse_imper_block()?;
    let span = span_to(start, &block.span);

    Ok(ast::PipelineDecl {
      name,
      markers,
      is_main,
      block,
      span,
    })
  }

  fn parse_imper_block(&mut self) -> Result<ast::ImperBlock, OpXError<'file>> {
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

    Ok(ast::ImperBlock {
      body,
      span: to_ast_span(block_start, block_end),
    })
  }

  fn parse_statement(&mut self) -> Result<ast::Statement, OpXError<'file>> {
    match self.kind() {
      Kind::InlineComment | Kind::BlockComment | Kind::DocComment => {
        Ok(ast::Statement::Comment(self.parse_comment()))
      }
      Kind::At => Ok(ast::Statement::Binding(self.parse_binding()?)),
      Kind::Identifier if self.current.text() == "if" => {
        Ok(ast::Statement::Branch(self.parse_branch()?))
      }
      Kind::Identifier => Ok(ast::Statement::Step(self.parse_step()?)),
      _ => Err(self.syntax_error(
        ParserErrorCode::UnexpectedBlockToken,
        &[("token", &format!("{:?}", self.kind()))],
      )),
    }
  }

  fn parse_step(&mut self) -> Result<ast::Step, OpXError<'file>> {
    let start = self.current.span();
    let mut path = vec![self.advance().text().to_string()];

    while self.at(&Kind::Dot) {
      self.advance();
      let seg = self.expect(&Kind::Identifier)?;
      path.push(seg.text().to_string());
    }

    self.skip_whitespace();
    let invocation = self.parse_invocation()?;
    let (needs, wants, export, name) = self.parse_step_modifiers()?;

    Ok(ast::Step {
      path,
      invocation,
      needs,
      wants,
      export,
      name,
      span: self.span_from(start),
    })
  }

  /// Typed capture of a step result: `@<type> NAME = step()`.
  fn parse_binding(&mut self) -> Result<ast::Binding, OpXError<'file>> {
    let start = self.current.span();
    self.advance(); // consume @

    self.assert_at(&Kind::Identifier, "expected type after @")?;
    let ty = self.advance().text().to_string();
    self.skip_whitespace();

    self.assert_at(&Kind::Identifier, "expected binding name")?;
    let name = self.advance().text().to_string();
    self.skip_whitespace();

    self.expect(&Kind::Equals)?;
    self.skip_whitespace();

    self.assert_at(&Kind::Identifier, "expected step after =")?;
    let step = self.parse_step()?;

    Ok(ast::Binding {
      ty,
      name,
      step,
      span: self.span_from(start),
    })
  }

  /// Surface `if` lowers into a branch with a single conditioned case, per
  /// the IR `branch`/`case`/`when` shape.
  fn parse_branch(&mut self) -> Result<ast::Branch, OpXError<'file>> {
    let start = self.current.span();
    self.advance(); // consume "if"
    self.skip_whitespace();

    let when = self.parse_expr()?;
    self.skip_trivia();

    let body = self.parse_imper_block()?;
    // Each case spans its own keyword-through-body region so that when
    // `else if` / `else` cases arrive, every case keeps a distinct anchor.
    // A single surface `if` is one case, so the branch covers the same text.
    let case_span = span_to(start, &body.span);
    let branch_span = case_span.clone();

    Ok(ast::Branch {
      cases: vec![ast::Case {
        when: Some(when),
        body,
        span: case_span,
      }],
      span: branch_span,
    })
  }

  fn parse_expr(&mut self) -> Result<ast::Expr, OpXError<'file>> {
    self.parse_infix_expr(0)
  }

  /// Precedence-climbing over the infix table. Left-associative: operands
  /// bind to the tightest operator at or above `min_bp`.
  fn parse_infix_expr(&mut self, min_bp: u8) -> Result<ast::Expr, OpXError<'file>> {
    let mut left = self.parse_atom_expr()?;

    loop {
      self.skip_whitespace();
      let Some((op, bp)) = infix_binding(self.kind()) else {
        break;
      };
      if bp < min_bp {
        break;
      }

      self.advance(); // consume the operator
      self.skip_whitespace();
      let right = self.parse_infix_expr(bp + 1)?;

      let span = join_spans(&left.span, &right.span);
      left = ast::Expr {
        kind: ast::ExprKind::Infix(ast::InfixExpr {
          op,
          left: Box::new(left),
          right: Box::new(right),
        }),
        span,
      };
    }

    Ok(left)
  }

  fn parse_atom_expr(&mut self) -> Result<ast::Expr, OpXError<'file>> {
    match self.kind() {
      Kind::Dollar => self.parse_var_expr(),
      Kind::StringLit => self.parse_string_expr(),
      _ => Err(self.expected_expression_error()),
    }
  }

  fn parse_var_expr(&mut self) -> Result<ast::Expr, OpXError<'file>> {
    let start = self.current.span();
    self.advance(); // consume $
    let name = self.expect(&Kind::Identifier)?;

    Ok(ast::Expr {
      kind: ast::ExprKind::Var(name.text().to_string()),
      span: self.span_from(start),
    })
  }

  fn parse_string_expr(&mut self) -> Result<ast::Expr, OpXError<'file>> {
    let start = self.current.span();
    let text = self.advance().text().to_string();

    Ok(ast::Expr {
      kind: ast::ExprKind::StringLit(text),
      span: self.span_from(start),
    })
  }

  fn expected_expression_error(&self) -> OpXError<'file> {
    self.syntax_error(
      ParserErrorCode::ExpectedIdentifier,
      &[
        ("expected", "expression"),
        ("got", &format!("{:?}", self.kind())),
      ],
    )
  }

  /// Parse a step's `( ArgList? )` invocation. Every surface form is modeled:
  /// positional atoms, `key: value` named args, `...$x` spreads,
  /// and object-literal arg values — no opaque balanced-paren blob remains.
  /// Commas between args are whitespace-equivalent per `invocation-arguments`.
  fn parse_invocation(&mut self) -> Result<ast::Invocation, OpXError<'file>> {
    let open = self.expect(&Kind::ParenLeft)?.span();

    let mut args = Vec::new();
    loop {
      self.skip_trivia();
      if self.at(&Kind::ParenRight) {
        let close = self.advance().span();
        return Ok(ast::Invocation {
          args,
          span: to_ast_span(open, close),
        });
      }
      // EOF or a block-closing `}` means the call never reached its `)` — a
      // bare `}` can't begin an arg (only `{` opens an object value).
      if self.at_eof() || self.at(&Kind::BraceRight) {
        return Err(self.unclosed_call_error());
      }
      args.push(self.parse_invocation_arg()?);
      self.expect_arg_separator()?;
    }
  }

  /// One argument: a `...$x` spread, an identifier-led arg (named or a bare
  /// positional ident), or any other positional atom value.
  fn parse_invocation_arg(&mut self) -> Result<ast::InvocationArg, OpXError<'file>> {
    let start = self.current.span();
    let kind = match self.kind() {
      Kind::Dot => self.parse_spread_arg_kind()?,
      Kind::Identifier => self.parse_identifier_led_arg_kind()?,
      _ => ast::InvocationArgKind::Positional(self.parse_arg_value()?),
    };

    Ok(ast::InvocationArg {
      kind,
      span: self.span_from(start),
    })
  }

  /// `SpreadArg = '...' '$' IDENT`. The lexer emits three separate `Dot`
  /// tokens for `...`, so we consume them one at a time.
  fn parse_spread_arg_kind(&mut self) -> Result<ast::InvocationArgKind, OpXError<'file>> {
    self.expect(&Kind::Dot)?;
    self.expect(&Kind::Dot)?;
    self.expect(&Kind::Dot)?;
    self.expect(&Kind::Dollar)?;
    let name = self.expect(&Kind::Identifier)?;
    Ok(ast::InvocationArgKind::Spread(name.text().to_string()))
  }

  /// An identifier followed by `:` is a `NamedArg` (a single-segment key);
  /// otherwise it is a positional ident atom, which may be a dotted op path
  /// such as `git.bump`.
  fn parse_identifier_led_arg_kind(&mut self) -> Result<ast::InvocationArgKind, OpXError<'file>> {
    let head = self.advance().text().to_string();

    // A `key:` named arg keys off a single bare identifier; a `.` instead
    // continues a dotted positional atom (e.g. `condition.all(git.bump)`).
    if self.at(&Kind::Colon) {
      self.advance();
      self.skip_whitespace();
      return Ok(ast::InvocationArgKind::Named {
        name: head,
        value: self.parse_arg_value()?,
      });
    }

    let ident = self.continue_dotted_ident(head);
    Ok(ast::InvocationArgKind::Positional(ast::ArgValue::Atom(
      ast::ArgAtom::Ident(ident),
    )))
  }

  /// Extend an already-consumed identifier head with any `.segment` tail so a
  /// dotted op path (`git.bump`) lexed as `IDENT '.' IDENT` reads as one atom.
  fn continue_dotted_ident(&mut self, head: String) -> String {
    let mut ident = head;
    while self.at(&Kind::Dot) {
      self.advance();
      ident.push('.');
      if self.at(&Kind::Identifier) {
        ident.push_str(self.advance().text());
      }
    }
    ident
  }

  /// `ArgValue = '{' (ObjKey ':' Atom)* '}' | Atom`.
  fn parse_arg_value(&mut self) -> Result<ast::ArgValue, OpXError<'file>> {
    if self.at(&Kind::BraceLeft) {
      return Ok(ast::ArgValue::Object(self.parse_object_arg()?));
    }
    Ok(ast::ArgValue::Atom(self.parse_arg_atom()?))
  }

  /// The `'{' (ObjKey ':' Atom)* '}'` object-literal body. Entry separators
  /// are whitespace-equivalent commas, matching the outer arg list.
  fn parse_object_arg(&mut self) -> Result<Vec<ast::ObjectEntry>, OpXError<'file>> {
    self.expect(&Kind::BraceLeft)?;

    let mut entries = Vec::new();
    loop {
      self.skip_trivia();
      if self.at(&Kind::BraceRight) {
        self.advance();
        return Ok(entries);
      }
      if self.at_eof() {
        return Err(self.syntax_error(
          ParserErrorCode::UnclosedBlock,
          &[
            ("expected", "BraceRight"),
            ("got", &format!("{:?}", self.kind())),
          ],
        ));
      }
      entries.push(self.parse_object_entry()?);
      self.expect_arg_separator()?;
    }
  }

  fn parse_object_entry(&mut self) -> Result<ast::ObjectEntry, OpXError<'file>> {
    let key = self.parse_object_key()?;
    self.skip_whitespace();
    self.expect(&Kind::Colon)?;
    self.skip_whitespace();
    let value = self.parse_arg_atom()?;
    Ok(ast::ObjectEntry { key, value })
  }

  /// `ObjKey = IDENT | STRING_LIT`.
  fn parse_object_key(&mut self) -> Result<ast::ObjectKey, OpXError<'file>> {
    match self.kind() {
      Kind::Identifier => Ok(ast::ObjectKey::Ident(self.advance().text().to_string())),
      Kind::StringLit => Ok(ast::ObjectKey::Literal(self.advance().text().to_string())),
      _ => Err(self.syntax_error(
        ParserErrorCode::ExpectedIdentifier,
        &[
          ("expected", "object key"),
          ("got", &format!("{:?}", self.kind())),
        ],
      )),
    }
  }

  /// `Atom = Literal | VarRef | IDENT`. A bare identifier may be a dotted op
  /// path (`git.bump`), kept as a single atom.
  fn parse_arg_atom(&mut self) -> Result<ast::ArgAtom, OpXError<'file>> {
    match self.kind() {
      Kind::Identifier => {
        let head = self.advance().text().to_string();
        Ok(ast::ArgAtom::Ident(self.continue_dotted_ident(head)))
      }
      Kind::StringLit => Ok(ast::ArgAtom::Literal(self.advance().text().to_string())),
      Kind::Dollar => {
        self.advance();
        let name = self.expect(&Kind::Identifier)?;
        Ok(ast::ArgAtom::Var(name.text().to_string()))
      }
      _ => Err(self.syntax_error(
        ParserErrorCode::ExpectedIdentifier,
        &[
          ("expected", "argument atom"),
          ("got", &format!("{:?}", self.kind())),
        ],
      )),
    }
  }

  /// Args are separated by whitespace, an optional comma, or the closing
  /// paren/brace — commas are whitespace-equivalent per `invocation-arguments`.
  fn expect_arg_separator(&mut self) -> Result<(), OpXError<'file>> {
    self.skip_trivia();
    if self.at(&Kind::Comma) {
      self.advance();
    }
    Ok(())
  }

  fn unclosed_call_error(&self) -> OpXError<'file> {
    self.syntax_error(
      ParserErrorCode::UnclosedCall,
      &[
        ("expected", "ParenRight"),
        ("got", &format!("{:?}", self.kind())),
      ],
    )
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

/// The infix operator table: token kind -> (operator, binding power).
/// Operators will eventually be registry-declared (`infix`/`precedence`/
/// `symbol` in the registry contract); the slice ships `==` only.
fn infix_binding(kind: &Kind) -> Option<(ast::InfixOp, u8)> {
  match kind {
    Kind::EqEq => Some((ast::InfixOp::Eq, 1)),
    _ => None,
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

/// Span from a token's start through the end of an already-built node span.
fn span_to(start: Span, end: &ast::AstSpan) -> ast::AstSpan {
  ast::AstSpan {
    file: end.file.clone(),
    start_line: start.start().line,
    start_col: start.start().column,
    end_line: end.end_line,
    end_col: end.end_col,
  }
}

/// Span covering two adjacent node spans, from the start of the first
/// through the end of the second.
fn join_spans(start: &ast::AstSpan, end: &ast::AstSpan) -> ast::AstSpan {
  ast::AstSpan {
    file: start.file.clone(),
    start_line: start.start_line,
    start_col: start.start_col,
    end_line: end.end_line,
    end_col: end.end_col,
  }
}

pub fn parse<'a>(path: &'a Path, source: &'a str) -> Result<ast::File, OpXError<'a>> {
  Parser::new(path, source).parse_file()
}

#[cfg(test)]
mod tests {
  use super::*;
  use ast::{
    ArgAtom, ArgValue, AstSpan, CommentKind, Expr, ExprKind, File, InfixExpr, InfixOp,
    InvocationArg, InvocationArgKind, NeedRef, ObjectEntry, ObjectKey, PipelineMarker, Statement,
    TopLevel,
  };
  use std::path::Path;

  /// Expected-value constructors. Expr equality is structural (spans are not
  /// compared), so dummy spans suffice.
  fn var(name: &str) -> Expr {
    Expr {
      kind: ExprKind::Var(name.to_string()),
      span: AstSpan::dummy(),
    }
  }

  fn lit(value: &str) -> Expr {
    Expr {
      kind: ExprKind::StringLit(value.to_string()),
      span: AstSpan::dummy(),
    }
  }

  fn eq_infix(left: Expr, right: Expr) -> Expr {
    Expr {
      kind: ExprKind::Infix(InfixExpr {
        op: InfixOp::Eq,
        left: Box::new(left),
        right: Box::new(right),
      }),
      span: AstSpan::dummy(),
    }
  }

  /// Invocation-arg expected-value constructors. `InvocationArg` equality is
  /// structural too, so dummy spans suffice on the wrapper.
  fn arg(kind: InvocationArgKind) -> InvocationArg {
    InvocationArg {
      kind,
      span: AstSpan::dummy(),
    }
  }

  fn pos_ident(name: &str) -> InvocationArg {
    arg(InvocationArgKind::Positional(ArgValue::Atom(
      ArgAtom::Ident(name.to_string()),
    )))
  }

  fn pos_lit(value: &str) -> InvocationArg {
    arg(InvocationArgKind::Positional(ArgValue::Atom(
      ArgAtom::Literal(value.to_string()),
    )))
  }

  fn pos_var(name: &str) -> InvocationArg {
    arg(InvocationArgKind::Positional(ArgValue::Atom(ArgAtom::Var(
      name.to_string(),
    ))))
  }

  fn named_ident(name: &str, value: &str) -> InvocationArg {
    arg(InvocationArgKind::Named {
      name: name.to_string(),
      value: ArgValue::Atom(ArgAtom::Ident(value.to_string())),
    })
  }

  fn spread(name: &str) -> InvocationArg {
    arg(InvocationArgKind::Spread(name.to_string()))
  }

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
  fn step_multiline_invocation_then_modifier() {
    let file = test_parse(
      "@release {\n  bash.coverage(\n    threshold: 80,\n    overrides: { foo: 50 }\n  ) needs [lint]\n}",
    );
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };

    assert_eq!(s.path, vec!["bash", "coverage"]);
    assert_eq!(s.invocation.args.len(), 2);
    assert_eq!(s.needs, vec![NeedRef::Name("lint".to_string())]);
    assert_eq!(b.block.body.len(), 1);
  }

  // --- env blocks ---

  #[test]
  fn env_block_single_typed_entry() {
    let file = test_parse("env = {\n  @string MAIN_BRANCH: \"main\"\n}");
    let TopLevel::Env(env) = &file.items[0] else {
      panic!("expected Env");
    };

    assert_eq!(env.entries.len(), 1);
    assert_eq!(env.entries[0].name, "MAIN_BRANCH");
    assert_eq!(env.entries[0].ty, "string");
    assert_eq!(env.entries[0].default, Some(lit("main")));
  }

  #[test]
  fn env_block_multiple_entries() {
    let file = test_parse("env = {\n  @string A: \"x\",\n  @secret TOKEN\n}");
    let TopLevel::Env(env) = &file.items[0] else {
      panic!("expected Env");
    };

    assert_eq!(env.entries.len(), 2);
    assert_eq!(env.entries[0].name, "A");
    assert_eq!(env.entries[1].name, "TOKEN");
    assert_eq!(env.entries[1].ty, "secret");
    assert_eq!(env.entries[1].default, None);
  }

  #[test]
  fn env_block_inline() {
    let file = test_parse("env = { @string GREETING: \"hello\" }");
    let TopLevel::Env(env) = &file.items[0] else {
      panic!("expected Env");
    };

    assert_eq!(env.entries.len(), 1);
    assert_eq!(env.entries[0].name, "GREETING");
  }

  #[test]
  fn error_env_block_requires_equals() {
    let err = test_parse_err("env { }");
    assert_eq!(err.code.to_string(), "E003");
  }

  #[test]
  fn error_env_block_unclosed() {
    let err = test_parse_err("env = {\n  @string A: \"x\"");
    assert_eq!(err.code.to_string(), "E00D");
  }

  #[test]
  fn error_env_entry_requires_at() {
    let err = test_parse_err("env = { string A }");
    assert_eq!(err.code.to_string(), "E003");
  }

  #[test]
  fn error_env_default_rejects_var_ref() {
    let err = test_parse_err("env = { @string A: $B }");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
  }

  #[test]
  fn env_entries_separated_by_newline() {
    let file = test_parse("env = {\n  @string A: \"x\"\n  @string B: \"y\"\n}");
    let TopLevel::Env(env) = &file.items[0] else {
      panic!("expected Env");
    };

    assert_eq!(env.entries.len(), 2);
    assert_eq!(env.entries[1].name, "B");
  }

  #[test]
  fn error_env_entries_require_separator() {
    let err = test_parse_err("env = { @string A: \"x\" @string B: \"y\" }");
    assert_eq!(err.key.as_str(), "missing-statement-break");
    assert_eq!(err.code.to_string(), "E00F");
  }

  // --- typed bindings ---

  #[test]
  fn binding_typed_capture_of_step() {
    let file = test_parse("@release {\n  @string BRANCH = git.current-branch()\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Binding(binding) = &b.block.body[0] else {
      panic!("expected Binding");
    };

    assert_eq!(binding.ty, "string");
    assert_eq!(binding.name, "BRANCH");
    assert_eq!(binding.step.path, vec!["git", "current-branch"]);
    assert!(binding.step.invocation.args.is_empty());
  }

  #[test]
  fn binding_step_keeps_modifiers() {
    let file = test_parse("@release {\n  @string V = git.bump() needs [sync]\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Binding(binding) = &b.block.body[0] else {
      panic!("expected Binding");
    };

    assert_eq!(binding.step.needs, vec![NeedRef::Name("sync".to_string())]);
  }

  #[test]
  fn error_binding_requires_equals() {
    let err = test_parse_err("@release {\n  @string BRANCH git.current-branch()\n}");
    assert_eq!(err.code.to_string(), "E003");
  }

  #[test]
  fn error_binding_requires_step() {
    let err = test_parse_err("@release {\n  @string BRANCH = $OTHER\n}");
    assert_eq!(err.key.as_str(), "expected-identifier");
  }

  // --- branches ---

  #[test]
  fn if_eqeq_vars_lowers_to_branch_case_when() {
    let file =
      test_parse("@release {\n  if $BRANCH == $MAIN_BRANCH {\n    log.info(\"on main\")\n  }\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Branch(branch) = &b.block.body[0] else {
      panic!("expected Branch");
    };

    assert_eq!(branch.cases.len(), 1);
    let case = &branch.cases[0];
    assert_eq!(case.when, Some(eq_infix(var("BRANCH"), var("MAIN_BRANCH"))));

    let Statement::Step(s) = &case.body.body[0] else {
      panic!("expected Step in case body");
    };
    assert_eq!(s.path, vec!["log", "info"]);
    assert_eq!(s.invocation.args, vec![pos_lit("on main")]);
  }

  #[test]
  fn if_var_eqeq_string_literal() {
    let file = test_parse("@release {\n  if $BRANCH == \"main\" { deploy() }\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Branch(branch) = &b.block.body[0] else {
      panic!("expected Branch");
    };

    let Some(Expr {
      kind: ExprKind::Infix(infix),
      ..
    }) = &branch.cases[0].when
    else {
      panic!("expected infix when");
    };
    assert_eq!(*infix.right, lit("main"));
  }

  #[test]
  fn if_bare_var_condition() {
    let file = test_parse("@release {\n  if $READY { deploy() }\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Branch(branch) = &b.block.body[0] else {
      panic!("expected Branch");
    };

    assert_eq!(branch.cases[0].when, Some(var("READY")));
  }

  #[test]
  fn infix_chains_left_associative() {
    let file = test_parse("@release {\n  if $A == $B == $C { deploy() }\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Branch(branch) = &b.block.body[0] else {
      panic!("expected Branch");
    };

    let Some(Expr {
      kind: ExprKind::Infix(outer),
      ..
    }) = &branch.cases[0].when
    else {
      panic!("expected infix when");
    };
    assert_eq!(*outer.right, var("C"));
    let ExprKind::Infix(inner) = &outer.left.kind else {
      panic!("expected nested infix on the left");
    };
    assert_eq!(*inner.left, var("A"));
    assert_eq!(*inner.right, var("B"));
  }

  #[test]
  fn expr_spans_anchor_to_source() {
    let file = test_parse("@release {\n  if $BRANCH == \"main\" { deploy() }\n}");
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Branch(branch) = &b.block.body[0] else {
      panic!("expected Branch");
    };

    let when = branch.cases[0].when.as_ref().expect("expected when expr");
    assert_eq!(
      (
        when.span.start_line,
        when.span.start_col,
        when.span.end_line,
        when.span.end_col
      ),
      (2, 6, 2, 23),
      "infix span covers `$BRANCH == \"main\"`"
    );
  }

  #[test]
  fn error_if_requires_expression() {
    let err = test_parse_err("@release {\n  if == { }\n}");
    assert_eq!(err.key.as_str(), "expected-identifier");
  }

  #[test]
  fn error_if_requires_block() {
    let err = test_parse_err("@release {\n  if $A == $B deploy()\n}");
    assert_eq!(err.code.to_string(), "E00C");
  }

  // --- invocation args ---

  /// Pull the single step out of a one-statement `@release { ... }` fixture.
  fn parse_single_step(input: &str) -> ast::Step {
    let file = test_parse(input);
    let TopLevel::Pipeline(b) = &file.items[0] else {
      panic!("expected Pipeline");
    };
    let Statement::Step(s) = &b.block.body[0] else {
      panic!("expected Step");
    };
    s.clone()
  }

  #[test]
  fn call_args_empty_parens_are_modeled() {
    let s = parse_single_step("@release {\n  deploy()\n}");
    assert!(s.invocation.args.is_empty());
  }

  #[test]
  fn call_args_positional_literal_and_var() {
    let s = parse_single_step("@release {\n  deploy(\"prod\", $TARGET)\n}");
    assert_eq!(s.invocation.args, vec![pos_lit("prod"), pos_var("TARGET")]);
  }

  #[test]
  fn call_args_positional_dotted_idents() {
    let s = parse_single_step("@release {\n  condition.all(git.bump bash.shellcheck)\n}");
    assert_eq!(
      s.invocation.args,
      vec![pos_ident("git.bump"), pos_ident("bash.shellcheck")]
    );
  }

  #[test]
  fn call_args_named_atom() {
    let s = parse_single_step("@release {\n  bash.coverage(threshold: 80)\n}");
    assert_eq!(s.path, vec!["bash", "coverage"]);
    assert_eq!(s.invocation.args, vec![named_ident("threshold", "80")]);
  }

  #[test]
  fn call_args_named_var_value() {
    let s = parse_single_step("@release {\n  deploy(env: $ENV)\n}");
    assert_eq!(
      s.invocation.args,
      vec![arg(InvocationArgKind::Named {
        name: "env".to_string(),
        value: ArgValue::Atom(ArgAtom::Var("ENV".to_string())),
      })]
    );
  }

  #[test]
  fn call_args_spread() {
    let s = parse_single_step("@release {\n  self.bake(...$STAGED_FILES)\n}");
    assert_eq!(s.invocation.args, vec![spread("STAGED_FILES")]);
  }

  #[test]
  fn call_args_object_literal_value() {
    let s =
      parse_single_step("@release {\n  bash.coverage(overrides: { \"foo.sh\": 50 bar: $BAR })\n}");
    assert_eq!(
      s.invocation.args,
      vec![arg(InvocationArgKind::Named {
        name: "overrides".to_string(),
        value: ArgValue::Object(vec![
          ObjectEntry {
            key: ObjectKey::Literal("foo.sh".to_string()),
            value: ArgAtom::Ident("50".to_string()),
          },
          ObjectEntry {
            key: ObjectKey::Ident("bar".to_string()),
            value: ArgAtom::Var("BAR".to_string()),
          },
        ]),
      })]
    );
  }

  #[test]
  fn call_args_mixed_positional_named_spread() {
    let s = parse_single_step("@release {\n  run(first threshold: 80 ...$REST)\n}");
    assert_eq!(
      s.invocation.args,
      vec![
        pos_ident("first"),
        named_ident("threshold", "80"),
        spread("REST"),
      ]
    );
  }

  #[test]
  fn call_args_commas_are_whitespace_equivalent() {
    let with_commas = parse_single_step("@release {\n  run(a, b, c)\n}");
    let without_commas = parse_single_step("@release {\n  run(a b c)\n}");
    assert_eq!(with_commas.invocation.args, without_commas.invocation.args);
    assert_eq!(
      with_commas.invocation.args,
      vec![pos_ident("a"), pos_ident("b"), pos_ident("c")]
    );
  }

  #[test]
  fn call_args_multiline_invocation() {
    let s = parse_single_step(
      "@release {\n  bash.coverage(\n    threshold: 80\n    overrides: { foo: 50 }\n  )\n}",
    );
    assert_eq!(
      s.invocation.args,
      vec![
        named_ident("threshold", "80"),
        arg(InvocationArgKind::Named {
          name: "overrides".to_string(),
          value: ArgValue::Object(vec![ObjectEntry {
            key: ObjectKey::Ident("foo".to_string()),
            value: ArgAtom::Ident("50".to_string()),
          }]),
        }),
      ]
    );
  }

  #[test]
  fn error_invocation_spread_requires_var() {
    let err = test_parse_err("@release {\n  run(...REST)\n}");
    assert_eq!(err.code.to_string(), "E003");
  }

  #[test]
  fn error_invocation_object_requires_key() {
    let err = test_parse_err("@release {\n  run(opts: { : 50 })\n}");
    assert_eq!(err.key.as_str(), "expected-identifier");
  }

  #[test]
  fn error_invocation_unclosed_object() {
    let err = test_parse_err("@release {\n  run(opts: { foo: 50");
    assert_eq!(err.code.to_string(), "E00D");
  }

  // --- smoke-test slice fixture ---

  #[test]
  fn parses_engine_smoke_test_fixture() {
    let source = include_str!("../../../test/fixtures/engine/basic.ops");
    let file = test_parse(source);

    let TopLevel::Env(env) = &file.items[1] else {
      panic!("expected Env after leading comment");
    };
    assert_eq!(env.entries[0].name, "MAIN_BRANCH");

    let TopLevel::Pipeline(b) = &file.items[2] else {
      panic!("expected Pipeline");
    };
    assert!(b.is_main);
    assert_eq!(b.name, "release");
    assert!(matches!(&b.block.body[0], Statement::Binding(_)));
    assert!(matches!(&b.block.body[1], Statement::Branch(_)));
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
    let err = test_parse_err("@release { : }");
    assert_eq!(err.key.as_str(), "unexpected-block-token");
    assert_eq!(err.code.to_string(), "E013");
  }

  #[test]
  fn error_binding_requires_type_after_at() {
    let err = test_parse_err("@release { @ }");
    assert_eq!(err.key.as_str(), "expected-identifier");
    assert_eq!(err.code.to_string(), "E010");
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
