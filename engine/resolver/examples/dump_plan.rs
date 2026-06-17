//! Dump a resolved plan from an IR file and a registry file.
//!
//! This is the resolver's artifact harness: it resolves an IR file (hand-written,
//! or produced by `ops <file> --json`) against a registry and prints the resolved
//! plan JSON to stdout, with diagnostics on stderr. Handy for eyeballing a plan
//! while the `ops resolve` CLI wiring lands in a later tier.
//!
//! ```sh
//! cargo run -p resolver --example dump_plan -- \
//!   resolver/tests/fixtures/deploy.ir.json \
//!   resolver/tests/fixtures/registry.deploy.json
//! ```

use std::process::ExitCode;

fn main() -> ExitCode {
  let mut args = std::env::args().skip(1);
  let (Some(ir_path), Some(registry_path)) = (args.next(), args.next()) else {
    eprintln!("usage: dump_plan <ir.json> <registry.json>");
    return ExitCode::from(2);
  };

  let ir = match std::fs::read_to_string(&ir_path) {
    Ok(text) => text,
    Err(error) => return fail(&format!("reading {ir_path}: {error}")),
  };
  let registry = match std::fs::read_to_string(&registry_path) {
    Ok(text) => text,
    Err(error) => return fail(&format!("reading {registry_path}: {error}")),
  };

  let outcome = match resolver::resolve(&ir, &registry) {
    Ok(outcome) => outcome,
    Err(error) => return fail(&error.to_string()),
  };

  println!("{}", outcome.plan.to_json());
  report_diagnostics(&outcome);

  if outcome.is_ok() {
    ExitCode::SUCCESS
  } else {
    ExitCode::FAILURE
  }
}

/// Print every diagnostic as a one-line `severity key: message` to stderr.
fn report_diagnostics(outcome: &resolver::ResolveOutcome) {
  for diagnostic in &outcome.diagnostics {
    eprintln!(
      "{} {}: {}",
      diagnostic.severity, diagnostic.key, diagnostic.message
    );
  }
}

/// Print a fatal message and signal the load-failure exit code.
fn fail(message: &str) -> ExitCode {
  eprintln!("error: {message}");
  ExitCode::FAILURE
}
