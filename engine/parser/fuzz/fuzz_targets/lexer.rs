#![no_main]

use std::path::Path;

use libfuzzer_sys::fuzz_target;
use parser::{lexer::Lexer, token::Kind};

const TOKEN_LIMIT_PADDING: usize = 32;
const TOKEN_LIMIT_MULTIPLIER: usize = 4;

fuzz_target!(|data: &[u8]| {
  let source = String::from_utf8_lossy(data);
  lex_until_eof(&source);
});

fn lex_until_eof(source: &str) {
  let mut lexer = Lexer::new(Path::new("fuzz-input.ops"), source);

  for _ in 0..token_limit(source) {
    if lexer.next().kind() == &Kind::EOF {
      return;
    }
  }

  panic!("lexer did not reach EOF within token budget");
}

fn token_limit(source: &str) -> usize {
  source
    .len()
    .saturating_mul(TOKEN_LIMIT_MULTIPLIER)
    .saturating_add(TOKEN_LIMIT_PADDING)
}
