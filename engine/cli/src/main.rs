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
  run(cli);
}

fn run(cli: Cli) {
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

#[cfg(test)]
mod tests {
  use super::*;
  use std::fs;

  fn cli(args: &[&str]) -> Cli {
    Cli::try_parse_from(args).expect("cli args should parse")
  }

  fn temp_opx_file(source: &str) -> PathBuf {
    let path = std::env::temp_dir().join(format!(
      "opx-cli-{}-{}.opx",
      std::process::id(),
      source.len()
    ));
    fs::write(&path, source).expect("test file should be written");
    path
  }

  #[test]
  fn parses_root_files_and_global_json_flag() {
    let cli = cli(&["opc", "--json", "first.opx", "second.opx"]);

    assert!(cli.json);
    assert!(cli.command.is_none());
    assert_eq!(
      cli.files,
      vec![PathBuf::from("first.opx"), PathBuf::from("second.opx")]
    );
  }

  #[test]
  fn parses_parse_subcommand_files() {
    let cli = cli(&["opc", "parse", "pipeline.opx"]);
    let Some(Command::Parse(args)) = cli.command else {
      panic!("expected parse command");
    };

    assert_eq!(args.files, vec![PathBuf::from("pipeline.opx")]);
  }

  #[test]
  fn parses_nested_cache_subcommands() {
    let info = cli(&["opc", "cache", "info"]);
    assert!(matches!(
      info.command,
      Some(Command::Cache {
        command: CacheCommand::Info
      })
    ));

    let clear = cli(&["opc", "cache", "clear"]);
    assert!(matches!(
      clear.command,
      Some(Command::Cache {
        command: CacheCommand::Clear
      })
    ));
  }

  #[test]
  fn parses_nested_registry_subcommands() {
    let find = cli(&["opc", "registry", "find", "deploy"]);
    assert!(matches!(
      find.command,
      Some(Command::Registry {
        subcommand: RegistryCommand::Find { pattern }
      }) if pattern == "deploy"
    ));

    let list = cli(&["opc", "registry", "list"]);
    assert!(matches!(
      list.command,
      Some(Command::Registry {
        subcommand: RegistryCommand::List
      })
    ));

    let explain = cli(&["opc", "registry", "explain", "git.bump"]);
    assert!(matches!(
      explain.command,
      Some(Command::Registry {
        subcommand: RegistryCommand::Explain { op }
      }) if op == "git.bump"
    ));
  }

  #[test]
  fn parses_leaf_subcommands() {
    let errsplain = cli(&["opc", "errsplain", "E001"]);
    assert!(matches!(
      errsplain.command,
      Some(Command::Errsplain { code }) if code == "E001"
    ));

    let why = cli(&["opc", "why", "deploy"]);
    assert!(matches!(
      why.command,
      Some(Command::Why { target }) if target == "deploy"
    ));
  }

  #[test]
  fn dispatches_non_exiting_subcommands() {
    run(cli(&["opc", "cache", "info"]));
    run(cli(&["opc", "cache", "clear"]));
    run(cli(&["opc", "registry", "find", "deploy"]));
    run(cli(&["opc", "registry", "list"]));
    run(cli(&["opc", "registry", "explain", "git.bump"]));
    run(cli(&["opc", "errsplain", "E001"]));
    run(cli(&["opc", "why", "deploy"]));
  }

  #[test]
  fn parse_command_reads_and_parses_valid_files() {
    let path = temp_opx_file("@release {}\n");

    run(Cli {
      json: false,
      files: Vec::new(),
      command: Some(Command::Parse(FilesArgs {
        files: vec![path.clone()],
      })),
    });

    fs::remove_file(path).expect("test file should be removed");
  }
}
