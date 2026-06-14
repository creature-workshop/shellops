use crate::file::Span;

#[derive(Debug)]
pub struct Token<'file> {
  kind: Kind,
  span: Span<'file>,
  text: &'file str,
}

#[derive(Debug, PartialEq)]
pub enum Kind {
  Identifier,
  ParenLeft,
  ParenRight,
  BraceLeft,
  BraceRight,
  BracketLeft,
  BracketRight,
  Colon,
  Equals,
  EqEq,
  Dot,
  Dollar,
  At,
  Slash,
  Comma,
  StringLit,
  TemplateLit,
  Backtick,
  Newline,
  InlineComment,
  BlockComment,
  DocComment,
  Whitespace,
  EOF,
}

impl<'file> Token<'file> {
  pub fn new(kind: Kind, span: Span<'file>, text: &'file str) -> Self {
    Self { kind, span, text }
  }

  pub fn text(&self) -> &str {
    &self.text
  }

  pub fn kind(&self) -> &Kind {
    &self.kind
  }

  pub fn span(&self) -> Span<'file> {
    self.span
  }

  pub fn eof(span: Span<'file>) -> Token<'file> {
    Token::new(Kind::EOF, span, "")
  }
}
