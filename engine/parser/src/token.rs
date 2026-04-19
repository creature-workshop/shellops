use crate::span::Span;

pub struct Token {
  kind: TokenKind,
  span: Span,
  text: String,
}

pub enum TokenKind {
  Identifier,
  ParenLeft,
  ParenRight,
  BraceLeft,
  BraceRight,
  BracketLeft,
  BracketRight,
  Colon,
  Equals,
  Dot,
  Dollar,
  Comma,
  StringLit,
  TemplateLit,
  Flag,
  Newline,
  Comment,
  BlockComment,
  DocComment,
  Eof,
}

impl Token {
  pub fn new(kind: TokenKind, span: Span, text: String) -> Self {
    Self { kind, span, text }
  }
}
