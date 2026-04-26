/*!
 * CLI surface for `opx`, the shellops POSIX shell transpiler
 */

use clap::{Args, Parser, Subcommand};
use std::path::PathBuf;

#[derive(Parser)]
#[command(
  name="opx",
  version,
  about = "The shellops POSIX shell transpiler backend",
  long_about = None,
  after_help = "See opx help <command> for more info.",
  arg_required_else_help = true,
)]
struct Cli {
  /// Emit output as machine-readable JSON
  #[arg(long, global = true)]
  json: bool,

  /// Entrypoints to compile
  #[arg(value_name = "FILE")]
  files: Vec<PathBuf>,

  /// Subcommand to execute
  #[command(subcommand)]
  command: Option<Command>,
}

#[derive(Subcommand)]
enum Command {
  /// Parse an .opx files and dump the AST
  Parse(FilesArgs),

  /// Manage the .opcache
  Cache {
    #[command(subcommand)]
    command: CacheCommand,
  },

  /// Inspect your project's operations registry
  Registry {
    #[command(subcommand)]
    subcommand: RegistryCommand,
  },

  /// Explain an error code or key from the error catalog
  Errsplain {
    /// Error code (e.g. E001) or key (e.g. unresolved-import)
    code: String,
  },

  /// Explain why an op, pipeline, or dependency is included
  /// Similar to `yarn why` or other dependency reporting tools.
  Why {
    /// Op name, pipeline path, or dependency identifier
    target: String,
  },
}

#[derive(Args)]
struct FilesArgs {
  /// Files to operate on
  #[arg(value_name = "FILE", required = true)]
  files: Vec<PathBuf>,
}

#[derive(Subcommand)]
enum CacheCommand {
  /// Describe the state of the cache
  Info,

  /// Clear the cache
  Clear,
}

#[derive(Subcommand)]
enum RegistryCommand {
  /// Find operations in the registry
  Find {
    /// Pattern to match against the registry
    pattern: String,
  },

  /// List all operations in the registry
  List,

  /// Explain an operation in the registry
  Explain {
    /// Operation to explain
    op: String,
  },
}

fn main() {
  let cli = Cli::parse();
  let json = cli.json;

  match cli.command {
    None => compile(cli.files, json),
    Some(Command::Parse(args)) => parse(args.files, json),
    Some(Command::Cache { command }) => cache(command),
    Some(Command::Registry { subcommand }) => registry(subcommand),
    Some(Command::Errsplain { code }) => errsplain(code),
    Some(Command::Why { target }) => why(target),
  }
}

fn parse(args: Vec<PathBuf>, json: bool) {
  for path in &args {
    let source = match std::fs::read_to_string(path) {
      Ok(s) => s,
      Err(e) => {
        eprintln!("error reading {}: {e}", path.display());
        std::process::exit(1);
      }
    };

    match parser::parse(path, &source) {
      Ok(ast) => println!("{ast:#?}"),
      Err(e) => exit_with_error(e.with_source(&source), json),
    }
  }
}

fn cache(subcommand: CacheCommand) {
  match subcommand {
    CacheCommand::Info => cache_info(),
    CacheCommand::Clear => cache_clear(),
  }
}

fn cache_info() {
  println!("Cache information");
}

fn cache_clear() {
  println!("Clearing cache");
}

fn registry(subcommand: RegistryCommand) {
  match subcommand {
    RegistryCommand::Find { pattern } => registry_find(pattern),
    RegistryCommand::List => registry_list(),
    RegistryCommand::Explain { op } => registry_explain(op),
  }
}

fn registry_find(pattern: String) {
  println!("Finding registry entries matching: {pattern}");
}

fn registry_list() {
  println!("Listing registry entries");
}

fn registry_explain(op: String) {
  println!("Explaining registry entry: {op}");
}

fn errsplain(code: String) {
  println!("Explaining error code: {code}");
}

fn why(target: String) {
  println!("Explaining why: {target}");
}

fn compile(entrypoints: Vec<PathBuf>, json: bool) {
  for path in &entrypoints {
    let source = match std::fs::read_to_string(path) {
      Ok(s) => s,
      Err(e) => {
        eprintln!("error reading {}: {e}", path.display());
        std::process::exit(1);
      }
    };

    match parser::parse(path, &source) {
      Ok(_) => {}
      Err(e) => exit_with_error(e.with_source(&source), json),
    }
  }

  eprintln!(
    "compile output is unavailable until the shellops IR schema is defined; use `opc parse` to inspect the AST"
  );
  std::process::exit(1);
}

fn exit_with_error(error: errors::OpXError<'_>, json: bool) -> ! {
  if json {
    println!(
      "{}",
      serde_json::to_string_pretty(&error.to_diagnostic()).unwrap()
    );
  } else {
    eprint!("{error}");
  }

  std::process::exit(1);
}
