//! The resolution result and pre-resolution load errors.
//!
//! [`ResolveOutcome`] pairs the always-populated plan with the diagnostics the
//! passes produced; [`LoadError`] covers the malformed-input failures that stop
//! resolution before any pass runs.

use crate::plan::ResolvedPlan;
use errors::{Diagnostic, Severity};

/// The result of resolving one IR file against a registry.
///
/// `plan` is always populated; `diagnostics` carries every error and warning
/// the passes produced. [`ResolveOutcome::is_ok`] reports whether the plan is
/// free of blocking errors.
#[derive(Debug)]
pub struct ResolveOutcome {
  pub plan: ResolvedPlan,
  pub diagnostics: Vec<Diagnostic>,
}

impl ResolveOutcome {
  /// Whether resolution produced no blocking (error-severity) diagnostics.
  pub fn is_ok(&self) -> bool {
    !self
      .diagnostics
      .iter()
      .any(|d| d.severity == Severity::Error)
  }

  /// The error-severity diagnostics only.
  pub fn errors(&self) -> Vec<&Diagnostic> {
    self
      .diagnostics
      .iter()
      .filter(|d| d.severity == Severity::Error)
      .collect()
  }

  /// The warning-severity diagnostics only.
  pub fn warnings(&self) -> Vec<&Diagnostic> {
    self
      .diagnostics
      .iter()
      .filter(|d| d.severity == Severity::Warn)
      .collect()
  }
}

/// Errors surfaced before resolution can begin (malformed inputs).
#[derive(Debug)]
pub enum LoadError {
  Ir(serde_json::Error),
  Registry(serde_json::Error),
}

impl std::fmt::Display for LoadError {
  fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
    match self {
      LoadError::Ir(error) => write!(f, "failed to parse IR: {error}"),
      LoadError::Registry(error) => write!(f, "failed to parse registry: {error}"),
    }
  }
}

impl std::error::Error for LoadError {}
