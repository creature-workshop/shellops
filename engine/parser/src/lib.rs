//! Document lexer and error scaffolding. Many items are not yet reached from a stable public
//! entry point; `dead_code` and broad Clippy allows keep CI aligned until the API is integrated.
#![allow(dead_code)]
#![allow(clippy::all)]

mod error;
mod file;
mod lexer;
mod token;
