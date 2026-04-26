#![allow(dead_code)]
#![allow(clippy::all)]
#![allow(unexpected_cfgs)]

pub mod file;
pub mod lexer;
pub mod parser;
pub mod token;

pub use parser::parse;
