use std::path::Path;

use crate::{
  file::{SourceFile, Span},
  token::{Kind, Token},
};

struct TemplateFrame {
  brace_depth: u32,
  triple: bool,
}

pub struct Lexer<'file> {
  file: SourceFile<'file>,
  template_stack: Vec<TemplateFrame>,
}

impl<'file> Lexer<'file> {
  pub fn new(path: &'file Path, source: &'file str) -> Self {
    Self {
      file: SourceFile::new(path, source),
      template_stack: Vec::new(),
    }
  }

  pub fn from_file(file: SourceFile<'file>) -> Lexer<'file> {
    Self {
      file,
      template_stack: Vec::new(),
    }
  }

  fn in_template_text(&self) -> bool {
    self
      .template_stack
      .last()
      .map_or(false, |f| f.brace_depth == 0)
  }

  fn in_interpolation(&self) -> bool {
    self
      .template_stack
      .last()
      .map_or(false, |f| f.brace_depth > 0)
  }

  fn current_template_is_triple(&self) -> bool {
    self.template_stack.last().map_or(false, |f| f.triple)
  }

  pub fn next(&mut self) -> Token<'file> {
    let here = self.file.cursor().here();
    if here >= self.file.source().len() {
      let pos = self.file.cursor().pos();
      return Token::eof(Span::new(self.file.path(), pos, pos));
    }

    let c = self.file.source()[here..].chars().next().unwrap();

    if self.in_template_text() {
      return self.template_text(c);
    }

    match c {
      ' ' | '\t' => self.whitespace(),
      '\n' => self.newline(),
      '(' => self.symbol(Kind::ParenLeft),
      ')' => self.symbol(Kind::ParenRight),
      '[' => self.symbol(Kind::BracketLeft),
      ']' => self.symbol(Kind::BracketRight),
      '{' => self.brace_left(),
      '}' => self.brace_right(),
      ':' => self.symbol(Kind::Colon),
      '=' => self.equals(),
      '.' => self.symbol(Kind::Dot),
      '$' => self.symbol(Kind::Dollar),
      '@' => self.symbol(Kind::At),
      '/' => self.symbol(Kind::Slash),
      '`' => self.backtick_open(),
      ',' => self.symbol(Kind::Comma),
      '#' => self.comment(),
      '"' | '\'' => self.string_lit(c),
      _ => self.identifier(),
    }
  }

  fn template_text(&mut self, c: char) -> Token<'file> {
    if c == '{' {
      self.template_stack.last_mut().unwrap().brace_depth = 1;
      return self.symbol(Kind::BraceLeft);
    }

    if c == '`' && self.is_template_closing() {
      let n = if self.current_template_is_triple() {
        3
      } else {
        1
      };
      self.template_stack.pop();
      return self.symbol_n(Kind::Backtick, n);
    }

    self.template_lit()
  }

  fn is_template_closing(&self) -> bool {
    if !self.current_template_is_triple() {
      return true;
    }
    let here = self.file.cursor().here();
    self.file.source()[here..].starts_with("```")
  }

  fn backtick_open(&mut self) -> Token<'file> {
    let rest = &self.file.source()[self.file.cursor().here()..];
    if rest.starts_with("```") {
      return self.triple_backtick();
    }
    self.backtick()
  }

  fn brace_left(&mut self) -> Token<'file> {
    if self.in_interpolation() {
      self.template_stack.last_mut().unwrap().brace_depth += 1;
    }
    self.symbol(Kind::BraceLeft)
  }

  fn brace_right(&mut self) -> Token<'file> {
    if self.in_interpolation() {
      self.template_stack.last_mut().unwrap().brace_depth -= 1;
    }
    self.symbol(Kind::BraceRight)
  }

  fn backtick(&mut self) -> Token<'file> {
    self.template_stack.push(TemplateFrame {
      brace_depth: 0,
      triple: false,
    });
    self.symbol(Kind::Backtick)
  }

  fn template_lit(&mut self) -> Token<'file> {
    let triple = self.current_template_is_triple();
    self.file.with_cursor(|cursor, src, file| {
      let mut next = cursor;
      loop {
        if next.here() >= src.len() {
          break;
        }

        let c = src[next.here()..].chars().next().unwrap();

        if c == '{' {
          break;
        }

        if c == '`' && (!triple || src[next.here()..].starts_with("```")) {
          break;
        }

        next = if c == '\n' {
          next.inc_nl()
        } else {
          next.inc(c)
        };
      }
      let text = &src[cursor.here()..next.here()];
      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::TemplateLit, span, text), next)
    })
  }

  fn comment(&mut self) -> Token<'file> {
    let rest = &self.file.source()[self.file.cursor().here()..];
    if rest.starts_with("###") {
      return self.comment_block();
    }

    if rest.starts_with("##") {
      return self.comment_doc();
    }

    return self.comment_inline();
  }

  fn comment_inline(&mut self) -> Token<'file> {
    self.file.with_cursor(|cursor, src, file| {
      let delim_len = 1;
      let after_delim = cursor.jump(delim_len);
      let mut next = after_delim;

      let mut end_delim = false;
      loop {
        if next.here() >= src.len() {
          break;
        }

        let c = src[next.here()..].chars().next().unwrap();
        if c == '\n' {
          next = next.inc_nl();
          end_delim = true;
          break;
        }

        next = next.inc(c);
      }

      let end = if end_delim {
        next.here() - delim_len
      } else {
        next.here()
      };
      let content = src[after_delim.here()..end].trim();

      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::InlineComment, span, content), next)
    })
  }

  fn comment_doc(&mut self) -> Token<'file> {
    self.file.with_cursor(|cursor, src, file| {
      let delim_len = 2;
      let after_delim = cursor.jump(delim_len);
      let mut next = after_delim;

      let mut end_delim = false;
      loop {
        if next.here() >= src.len() {
          break;
        }

        let c = src[next.here()..].chars().next().unwrap();
        next = if c == '\n' {
          next.inc_nl()
        } else {
          next.inc(c)
        };
        let text = &src[after_delim.here()..next.here()];
        if text.ends_with("##") {
          end_delim = true;
          break;
        }
      }

      let end = if end_delim {
        next.here() - delim_len
      } else {
        next.here()
      };
      let content = src[after_delim.here()..end].trim();

      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::DocComment, span, content), next)
    })
  }

  fn comment_block(&mut self) -> Token<'file> {
    self.file.with_cursor(|cursor, src, file| {
      let delim_len = 3;
      let after_delim = cursor.jump(delim_len);
      let mut next = after_delim;

      let mut end_delim = false;
      loop {
        if next.here() >= src.len() {
          break;
        }

        let c = src[next.here()..].chars().next().unwrap();
        next = if c == '\n' {
          next.inc_nl()
        } else {
          next.inc(c)
        };
        let text = &src[after_delim.here()..next.here()];
        if text.ends_with("###") {
          end_delim = true;
          break;
        }
      }

      let end = if end_delim {
        next.here() - delim_len
      } else {
        next.here()
      };
      let content = src[after_delim.here()..end].trim();

      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::BlockComment, span, content), next)
    })
  }

  fn string_lit(&mut self, quote: char) -> Token<'file> {
    let rest = &self.file.source()[self.file.cursor().here()..];
    let delimiter = format!("{quote}{quote}{quote}");
    if rest.starts_with(&delimiter) {
      self.string_multi_line(quote)
    } else {
      self.string_single_line(quote)
    }
  }

  fn string_single_line(&mut self, quote: char) -> Token<'file> {
    self.file.with_cursor(|cursor, src, file| {
      let mut next = cursor.inc(quote); // skip opening quote
      let mut closed = false;

      loop {
        let c = src[next.here()..].chars().next();
        match c {
          Some(ch) if ch == quote => {
            next = next.inc(quote); // skip closing quote
            closed = true;
            break;
          }
          Some('\n') => next = next.inc_nl(),
          Some(ch) => next = next.inc(ch),
          None => break, // unclosed — parser will handle the error
        }
      }

      let content_start = cursor.inc(quote).here();
      let content_end = if closed {
        next.here() - 1
      } else {
        next.here()
      };
      let text = &src[content_start..content_end];
      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::StringLit, span, text), next)
    })
  }

  fn string_multi_line(&mut self, quote: char) -> Token<'file> {
    self.file.with_cursor(|cursor, src, file| {
      let delimiter = format!("{quote}{quote}{quote}");
      let after_delim = cursor.jump(delimiter.len());
      let mut next = after_delim;

      let content_end = loop {
        if next.here() >= src.len() {
          break next.here();
        }

        if src[next.here()..].starts_with(&delimiter) {
          let content_end = next.here();
          next = next.jump(delimiter.len());
          break content_end;
        }

        let c = src[next.here()..].chars().next().unwrap();
        next = if c == '\n' {
          next.inc_nl()
        } else {
          next.inc(c)
        };
      };

      let text = &src[after_delim.here()..content_end];
      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::StringLit, span, text), next)
    })
  }

  fn identifier(&mut self) -> Token<'file> {
    self.file.with_cursor(|cursor, src, file| {
      let mut next = cursor.clone();

      loop {
        let (start, _) = next.peek(1);
        let opc = &src[start..].chars().next();
        if opc.is_none() {
          break;
        }

        let c = opc.unwrap();
        if !(c.is_ascii_alphanumeric() || c == '_' || c == '-') {
          break;
        }

        next = next.inc(c);
      }

      if next.here() == cursor.here() {
        let c = src[cursor.here()..].chars().next().unwrap();
        next = next.jump(c.len_utf8());
      }

      let text = &src[cursor.here()..next.here()];
      let span = Span::new(file, cursor.pos(), next.pos());

      (Token::new(Kind::Identifier, span, text), next)
    })
  }

  fn whitespace(&mut self) -> Token<'file> {
    self.file.with_cursor(|cursor, source, file| {
      let c = source[cursor.here()..].chars().next().unwrap();
      let next = cursor.inc(c);
      let text = &source[cursor.here()..next.here()];
      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(Kind::Whitespace, span, text), next)
    })
  }

  fn newline(&mut self) -> Token<'file> {
    self.file.with_cursor(|cursor, source, file| {
      let next = cursor.jump(1).nl();
      let text = &source[cursor.here()..next.here()];
      let span = Span::new(file, cursor.pos(), cursor.jump(1).pos());
      (Token::new(Kind::Newline, span, text), next)
    })
  }

  fn symbol(&mut self, kind: Kind) -> Token<'file> {
    self.file.with_cursor(|cursor, source, file| {
      let c = source[cursor.here()..].chars().next().unwrap();
      let next = cursor.inc(c);
      let text = &source[cursor.here()..next.here()];
      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(kind, span, text), next)
    })
  }

  /// Lex `=` vs `==`: a single equals is assignment, a double is the
  /// equality infix.
  fn equals(&mut self) -> Token<'file> {
    let rest = &self.file.source()[self.file.cursor().here()..];
    if rest.starts_with("==") {
      return self.symbol_n(Kind::EqEq, 2);
    }
    self.symbol(Kind::Equals)
  }

  fn symbol_n(&mut self, kind: Kind, n: usize) -> Token<'file> {
    self.file.with_cursor(|cursor, source, file| {
      let next = cursor.jump(n);
      let text = &source[cursor.here()..next.here()];
      let span = Span::new(file, cursor.pos(), next.pos());
      (Token::new(kind, span, text), next)
    })
  }

  fn triple_backtick(&mut self) -> Token<'file> {
    self.template_stack.push(TemplateFrame {
      brace_depth: 0,
      triple: true,
    });
    self.symbol_n(Kind::Backtick, 3)
  }
}

#[cfg(test)]
mod tests {
  use super::*;

  fn test_lexer<'a>(source: &'a str) -> Lexer<'a> {
    Lexer::new(Path::new("my/test/file.opx"), source)
  }

  fn assert_span(tok: &Token, start: (usize, usize), end: (usize, usize)) {
    let s = tok.span();
    assert_eq!(
      (
        s.start().line,
        s.start().column,
        s.end().line,
        s.end().column
      ),
      (start.0, start.1, end.0, end.1),
      "span mismatch for {:?} {:?}",
      tok.kind(),
      tok.text()
    );
  }

  #[test]
  fn handles_empty_file() {
    let mut lex = test_lexer("");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::EOF);
  }

  #[test]
  fn handles_emptied_file() {
    let mut lex = test_lexer("a s d f");
    for _ in 0..7 {
      let _ = lex.next();
    }

    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::EOF);
  }

  #[test]
  fn newline_kind() {
    let mut lex = test_lexer("\n");
    let tok = lex.next();

    assert_eq!(tok.kind(), &Kind::Newline);
  }

  #[test]
  fn newline_text() {
    let mut lex = test_lexer("\n");
    let tok = lex.next();

    assert_eq!(tok.text(), "\n");
  }

  #[test]
  fn double_quotes_kind() {
    let mut lex = test_lexer("\"'''\"");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
  }

  #[test]
  fn double_quotes_text() {
    let mut lex = test_lexer("\"'''\"");
    let tok = lex.next();
    assert_eq!(tok.text(), "'''");
  }

  #[test]
  fn single_quotes_kind() {
    let mut lex = test_lexer("'\"\"\"'");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
  }

  #[test]
  fn single_quotes_text() {
    let mut lex = test_lexer("'\"\"\"'");
    let tok = lex.next();
    assert_eq!(tok.text(), "\"\"\"");
  }

  #[test]
  fn tab_kind() {
    let mut lex = test_lexer("\t");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Whitespace);
  }

  #[test]
  fn tab_text() {
    let mut lex = test_lexer("\t");
    let tok = lex.next();
    assert_eq!(tok.text(), "\t");
  }

  #[test]
  fn space_kind() {
    let mut lex = test_lexer("  ");
    let mut toks: Vec<Token> = Vec::new();

    toks.push(lex.next());
    toks.push(lex.next());

    for tok in toks {
      assert_eq!(tok.kind(), &Kind::Whitespace);
    }
  }

  #[test]
  fn space_text() {
    let mut lex = test_lexer("  ");
    let mut toks: Vec<Token> = Vec::new();

    toks.push(lex.next());
    toks.push(lex.next());

    for tok in toks {
      assert_eq!(tok.text(), " ");
    }
  }

  #[test]
  fn mixed_whitespace() {
    let mut lex = test_lexer(" \t");
    let t1 = lex.next();
    let t2 = lex.next();
    assert_eq!(t1.kind(), t2.kind());
    assert_eq!(t1.kind(), &Kind::Whitespace);
    assert_ne!(t1.text(), t2.text());
    assert_eq!(t1.text(), " ");
    assert_eq!(t2.text(), "\t");
  }

  #[test]
  fn comment_inline_simple_kind() {
    let mut lex = test_lexer("# this is a comment");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::InlineComment);
  }

  #[test]
  fn comment_inline_simple_text() {
    let mut lex = test_lexer("# this is a comment");
    let tok = lex.next();
    assert_eq!(tok.text(), "this is a comment");
  }

  #[test]
  fn comment_inline_complex_kind() {
    let mut lex = test_lexer("needs # This is a comment\n");
    let _ = lex.next();
    let _ = lex.next();
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::InlineComment);
  }

  #[test]
  fn comment_inline_complex_text() {
    let mut lex = test_lexer("needs # This is a comment\n");
    let _ = lex.next();
    let _ = lex.next();
    let tok = lex.next();
    assert_eq!(tok.text(), "This is a comment");
  }

  #[test]
  fn comment_inline_strips_whitespace() {
    let mut lex = test_lexer("#   t e s t   ");
    let tok = lex.next();
    assert_eq!(tok.text(), "t e s t");
  }

  #[test]
  fn comment_inline_handles_no_whitespace() {
    let mut lex = test_lexer("#test");
    let tok = lex.next();
    assert_eq!(tok.text(), "test");
  }

  #[test]
  fn comment_inline_empty_with_whitespace() {
    let mut lex = test_lexer("#   ");
    let tok = lex.next();
    assert_eq!(tok.text(), "");
  }

  #[test]
  fn comment_inline_empty_no_whitespace() {
    let mut lex = test_lexer("#");
    let tok = lex.next();
    assert_eq!(tok.text(), "");
  }

  #[test]
  fn comment_doc_kind() {
    let mut lex = test_lexer("## doc comment ##");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::DocComment);
  }

  #[test]
  fn comment_doc_text_basic() {
    let mut lex = test_lexer("## doc comment ##");
    let tok = lex.next();
    assert_eq!(tok.text(), "doc comment");
  }

  #[test]
  fn comment_doc_multiline() {
    let mut lex = test_lexer("## doc\ncomment ##");
    let tok = lex.next();
    assert_eq!(tok.text(), "doc\ncomment");
    assert_eq!(tok.span().line_range(), (1, 2));
  }

  #[test]
  fn comment_doc_block_of_text() {
    let mut lex = test_lexer("##\nlet's see here...\n##");
    let tok = lex.next();
    assert_eq!(tok.text(), "let's see here...");
    assert_eq!(tok.span().line_range(), (1, 3));
  }

  #[test]
  fn comment_doc_no_end_delim() {
    let mut lex = test_lexer("##\nlet's\nsee\nhere...\n");
    let tok = lex.next();
    assert_eq!(tok.text(), "let's\nsee\nhere...");
    assert_eq!(tok.span().line_range(), (1, 5));
  }

  #[test]
  fn comment_doc_does_not_eat_post_comment_tokens() {
    let mut lex = test_lexer("lets ## see ## here");
    let _ = lex.next(); // "lets"
    let _ = lex.next(); // " "
    let tok = lex.next();
    assert_eq!(tok.text(), "see");
    assert_eq!(tok.span().line_range(), (1, 1));
  }

  #[test]
  fn comment_doc_no_trim() {
    let mut lex = test_lexer("##let's\nsee\nhere##");
    let tok = lex.next();
    assert_eq!(tok.text(), "let's\nsee\nhere");
    assert_eq!(tok.span().line_range(), (1, 3))
  }

  #[test]
  fn comment_block_kind() {
    let mut lex = test_lexer("### block comment ###");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::BlockComment);
  }

  #[test]
  fn comment_block_text_basic() {
    let mut lex = test_lexer("### block comment ###");
    let tok = lex.next();
    assert_eq!(tok.text(), "block comment");
  }

  #[test]
  fn comment_block_multiline() {
    let mut lex = test_lexer("### block\ncomment ###");
    let tok = lex.next();
    assert_eq!(tok.text(), "block\ncomment");
    assert_eq!(tok.span().line_range(), (1, 2));
  }

  #[test]
  fn comment_block_block_of_text() {
    let mut lex = test_lexer("###\nlet's see here...\n###");
    let tok = lex.next();
    assert_eq!(tok.text(), "let's see here...");
    assert_eq!(tok.span().line_range(), (1, 3));
  }

  #[test]
  fn comment_block_no_end_delim() {
    let mut lex = test_lexer("###\nlet's\nsee\nhere...\n");
    let tok = lex.next();
    assert_eq!(tok.text(), "let's\nsee\nhere...");
    assert_eq!(tok.span().line_range(), (1, 5));
  }

  #[test]
  fn comment_block_does_not_eat_post_comment_tokens() {
    let mut lex = test_lexer("lets ### see ### here");
    let _ = lex.next(); // "lets"
    let _ = lex.next(); // " "
    let tok = lex.next();
    assert_eq!(tok.text(), "see");
    assert_eq!(tok.span().line_range(), (1, 1));
  }

  #[test]
  fn comment_block_no_trim() {
    let mut lex = test_lexer("###let's\nsee\nhere###");
    let tok = lex.next();
    assert_eq!(tok.text(), "let's\nsee\nhere");
    assert_eq!(tok.span().line_range(), (1, 3))
  }

  #[test]
  fn identifier_simple() {
    let mut lex = test_lexer("hello");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "hello");
    assert_span(&tok, (1, 1), (1, 6));
  }

  #[test]
  fn identifier_with_digits() {
    let mut lex = test_lexer("abc123");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "abc123");
    assert_span(&tok, (1, 1), (1, 7));
  }

  #[test]
  fn identifier_kebab_case() {
    let mut lex = test_lexer("kebab-case");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "kebab-case");
    assert_span(&tok, (1, 1), (1, 11));
  }

  #[test]
  fn identifier_snake_case() {
    let mut lex = test_lexer("snake_case");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "snake_case");
    assert_span(&tok, (1, 1), (1, 11));
  }

  #[test]
  fn identifier_leading_underscore() {
    let mut lex = test_lexer("_private");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "_private");
    assert_span(&tok, (1, 1), (1, 9));
  }

  #[test]
  fn identifier_stops_at_symbol() {
    let mut lex = test_lexer("name:value");
    let tok = lex.next();
    assert_eq!(tok.text(), "name");
    assert_span(&tok, (1, 1), (1, 5));
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Colon);
    assert_span(&tok, (1, 5), (1, 6));
  }

  #[test]
  fn identifier_fallback_advances_for_unknown_symbol() {
    let mut lex = test_lexer("\n&");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Newline);

    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "&");
    assert_span(&tok, (2, 1), (2, 2));

    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::EOF);
  }

  #[test]
  fn comment_block_ignores_double_hash() {
    let mut lex = test_lexer("### has ## inside ###");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::BlockComment);
    assert_eq!(tok.text(), "has ## inside");
    assert_span(&tok, (1, 1), (1, 22));
  }

  #[test]
  fn comment_inline_tracks_line_after_newline() {
    let mut lex = test_lexer("# comment\nmore");
    let comment = lex.next();
    assert_span(&comment, (1, 1), (2, 1));
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "more");
    assert_span(&tok, (2, 1), (2, 5));
  }

  #[test]
  fn comment_inline_advances_over_non_ascii_text() {
    let mut lex = test_lexer("\0#�{");

    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "\0");

    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::InlineComment);
    assert_eq!(tok.text(), "�{");
    assert_span(&tok, (1, 2), (1, 5));

    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::EOF);
  }

  #[test]
  fn string_empty() {
    let mut lex = test_lexer("\"\"");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "");
    assert_span(&tok, (1, 1), (1, 3));
  }

  #[test]
  fn string_multiline_span() {
    let mut lex = test_lexer("\"line1\nline2\"");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "line1\nline2");
    assert_span(&tok, (1, 1), (2, 7));
  }

  #[test]
  fn string_triple_single_quotes() {
    let mut lex = test_lexer("'''line1\nline2'''");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "line1\nline2");
    assert_span(&tok, (1, 1), (2, 9));
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn string_triple_double_quotes() {
    let mut lex = test_lexer("\"\"\"line1\nline2\"\"\"");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "line1\nline2");
    assert_span(&tok, (1, 1), (2, 9));
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn triple_backtick_static_only() {
    let mut lex = test_lexer("```line1\nline2```");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let lit = lex.next();
    assert_eq!(lit.kind(), &Kind::TemplateLit);
    assert_eq!(lit.text(), "line1\nline2");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn string_triple_empty() {
    let mut lex = test_lexer("''''''");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "");
    assert_span(&tok, (1, 1), (1, 7));
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn string_triple_allows_other_triple_delimiters() {
    let mut lex = test_lexer("'''\"\"\"\n```'''");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "\"\"\"\n```");
    assert_span(&tok, (1, 1), (2, 7));
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn triple_backtick_interpolation() {
    let mut lex = test_lexer("```hello {$NAME}!```");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let t1 = lex.next();
    assert_eq!(t1.kind(), &Kind::TemplateLit);
    assert_eq!(t1.text(), "hello ");
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    let dollar = lex.next();
    assert_eq!(dollar.kind(), &Kind::Dollar);
    let name = lex.next();
    assert_eq!(name.kind(), &Kind::Identifier);
    assert_eq!(name.text(), "NAME");
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    let t2 = lex.next();
    assert_eq!(t2.kind(), &Kind::TemplateLit);
    assert_eq!(t2.text(), "!");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn triple_backtick_multiline_with_interpolation() {
    let mut lex = test_lexer("```\nHello, {$NAME}!\nLine 2\n```");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let t1 = lex.next();
    assert_eq!(t1.kind(), &Kind::TemplateLit);
    assert_eq!(t1.text(), "\nHello, ");
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().kind(), &Kind::Dollar);
    let name = lex.next();
    assert_eq!(name.kind(), &Kind::Identifier);
    assert_eq!(name.text(), "NAME");
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    let t2 = lex.next();
    assert_eq!(t2.kind(), &Kind::TemplateLit);
    assert_eq!(t2.text(), "!\nLine 2\n");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn triple_backtick_empty() {
    let mut lex = test_lexer("``````");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn triple_backtick_single_backtick_inside() {
    let mut lex = test_lexer("```a`b```");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let lit = lex.next();
    assert_eq!(lit.kind(), &Kind::TemplateLit);
    assert_eq!(lit.text(), "a`b");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn string_triple_unclosed_consumes_to_eof() {
    let mut lex = test_lexer("'''line1\nline2");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "line1\nline2");
    assert_span(&tok, (1, 1), (2, 6));
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn string_triple_continues_after_closing_delimiter() {
    let mut lex = test_lexer("'''a''' next");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::StringLit);
    assert_eq!(tok.text(), "a");
    assert_span(&tok, (1, 1), (1, 8));
    assert_eq!(lex.next().kind(), &Kind::Whitespace);
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "next");
  }

  #[test]
  fn basic_symbols() {
    let mut lex = test_lexer("()[]{}:=.$,");

    let expected = [
      Kind::ParenLeft,
      Kind::ParenRight,
      Kind::BracketLeft,
      Kind::BracketRight,
      Kind::BraceLeft,
      Kind::BraceRight,
      Kind::Colon,
      Kind::Equals,
      Kind::Dot,
      Kind::Dollar,
      Kind::Comma,
      Kind::EOF,
    ];

    for kind in expected {
      let tok = lex.next();
      assert_eq!(tok.kind(), &kind);
    }
  }

  #[test]
  fn double_equals_lexes_as_one_eqeq_token() {
    let mut lex = test_lexer("==");
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::EqEq);
    assert_eq!(tok.text(), "==");
    assert_span(&tok, (1, 1), (1, 3));
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn single_equals_stays_assignment() {
    let mut lex = test_lexer("= =");
    assert_eq!(lex.next().kind(), &Kind::Equals);
    assert_eq!(lex.next().kind(), &Kind::Whitespace);
    assert_eq!(lex.next().kind(), &Kind::Equals);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn eqeq_between_vars() {
    let mut lex = test_lexer("$A == $B");

    let expected = [
      (Kind::Dollar, "$"),
      (Kind::Identifier, "A"),
      (Kind::Whitespace, " "),
      (Kind::EqEq, "=="),
      (Kind::Whitespace, " "),
      (Kind::Dollar, "$"),
      (Kind::Identifier, "B"),
    ];

    for (kind, text) in expected {
      let tok = lex.next();
      assert_eq!(tok.kind(), &kind);
      assert_eq!(tok.text(), text);
    }
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn lex_step_invocation() {
    let mut lex = test_lexer("op.run(name: $VALUE)");

    let expected: Vec<(Kind, &str, (usize, usize), (usize, usize))> = vec![
      (Kind::Identifier, "op", (1, 1), (1, 3)),
      (Kind::Dot, ".", (1, 3), (1, 4)),
      (Kind::Identifier, "run", (1, 4), (1, 7)),
      (Kind::ParenLeft, "(", (1, 7), (1, 8)),
      (Kind::Identifier, "name", (1, 8), (1, 12)),
      (Kind::Colon, ":", (1, 12), (1, 13)),
      (Kind::Whitespace, " ", (1, 13), (1, 14)),
      (Kind::Dollar, "$", (1, 14), (1, 15)),
      (Kind::Identifier, "VALUE", (1, 15), (1, 20)),
      (Kind::ParenRight, ")", (1, 20), (1, 21)),
      (Kind::EOF, "", (1, 21), (1, 21)),
    ];

    for (kind, text, start, end) in &expected {
      let tok = lex.next();
      assert_eq!(
        tok.kind(),
        kind,
        "expected {:?} but got {:?} for {:?}",
        kind,
        tok.kind(),
        tok.text()
      );
      assert_eq!(tok.text(), *text);
      assert_span(&tok, *start, *end);
    }
  }

  #[test]
  fn slash_symbol() {
    let mut lex = test_lexer("/");
    let tok = lex.next();

    assert_eq!(tok.kind(), &Kind::Slash);
    assert_eq!(tok.text(), "/");
    assert_span(&tok, (1, 1), (1, 2));
  }

  #[test]
  fn constructs_from_existing_source_file() {
    let file = SourceFile::new(Path::new("existing.ops"), "deploy");
    let mut lex = Lexer::from_file(file);
    let tok = lex.next();

    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "deploy");
    assert_eq!(tok.span().file(), Path::new("existing.ops"));
  }

  // --- template literal tests ---

  #[test]
  fn template_empty() {
    let mut lex = test_lexer("``");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn template_static_only() {
    let mut lex = test_lexer("`hello`");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::TemplateLit);
    assert_eq!(tok.text(), "hello");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn template_preserves_special_chars() {
    let mut lex = test_lexer("`'\"\n\t  '\"`");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::TemplateLit);
    assert_eq!(tok.text(), "'\"\n\t  '\"");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
  }

  #[test]
  fn template_interpolation_only() {
    let mut lex = test_lexer("`{$NAME}`");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().kind(), &Kind::Dollar);
    let tok = lex.next();
    assert_eq!(tok.kind(), &Kind::Identifier);
    assert_eq!(tok.text(), "NAME");
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn template_static_then_interp_then_static() {
    let mut lex = test_lexer("`hi {$NAME} there`");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    let t1 = lex.next();
    assert_eq!(t1.kind(), &Kind::TemplateLit);
    assert_eq!(t1.text(), "hi ");
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().kind(), &Kind::Dollar);
    assert_eq!(lex.next().kind(), &Kind::Identifier);
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    let t2 = lex.next();
    assert_eq!(t2.kind(), &Kind::TemplateLit);
    assert_eq!(t2.text(), " there");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn template_balanced_braces_inside_interp() {
    let mut lex = test_lexer("`{ { } }`");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().kind(), &Kind::Whitespace);
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().kind(), &Kind::Whitespace);
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    assert_eq!(lex.next().kind(), &Kind::Whitespace);
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }

  #[test]
  fn template_adjacent_interps() {
    let mut lex = test_lexer("`{a}{b}`");
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().text(), "a");
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    assert_eq!(lex.next().kind(), &Kind::BraceLeft);
    assert_eq!(lex.next().text(), "b");
    assert_eq!(lex.next().kind(), &Kind::BraceRight);
    assert_eq!(lex.next().kind(), &Kind::Backtick);
    assert_eq!(lex.next().kind(), &Kind::EOF);
  }
}
