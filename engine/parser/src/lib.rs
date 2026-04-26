#![allow(dead_code)]
#![allow(clippy::all)]

pub mod error;
pub mod file;
pub mod lexer;
pub mod parser;
pub mod token;

pub use parser::parse;
