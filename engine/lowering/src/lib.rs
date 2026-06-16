//! AST → IR lowering for the shellops engine.
//!
//! Turns a parsed [`ast::File`] into the canonical `{ role, payload }` IR
//! document defined in `planning/docs/ir_schema.md`. The [`lower`] entrypoint
//! produces a [`Document`] — the IR consumed by the resolver and emitter, with
//! OPX as its canonical serialization.

pub mod document;
pub mod ir;
pub mod lower;

pub use document::Document;
pub use lower::lower;

/// `$schema` marker value for every Shellops IR document.
pub const SCHEMA: &str = "shellops-ir";

/// Contract version (`major.minor`) every IR document carries. The IR — the
/// `{ role, payload }` tree, with OPX as its canonical serialization — is the
/// contract between the lowering pass that produces it and the resolver,
/// emitter, and external tooling that consume it: bump the minor for
/// backward-compatible additions, the major for breaking changes.
pub const IR_VERSION: &str = "1.0";
