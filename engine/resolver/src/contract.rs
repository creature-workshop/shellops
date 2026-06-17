//! Resolver-plan contract markers.
//!
//! The schema marker tags a dumped plan; `plan_version` tracks the IR contract
//! and is bumped in lockstep with it.

/// The serialized schema marker for a dumped resolved plan.
pub const PLAN_SCHEMA: &str = "shellops-resolved-plan";

/// The resolver-plan contract version, bumped in lockstep with the IR.
pub const PLAN_VERSION: &str = "1.0";
