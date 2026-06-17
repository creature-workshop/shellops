//! The shellops resolver.

pub mod contract;
pub mod env;
pub mod error;
pub mod graph;
pub mod ir;
pub mod outcome;
pub mod plan;
pub mod registry;
pub mod resolve;
pub mod safety;
pub mod validate;

pub use ir::IrFile;
pub use outcome::{LoadError, ResolveOutcome};
pub use plan::ResolvedPlan;
pub use registry::Registry;
pub use resolve::{resolve, resolve_file};
