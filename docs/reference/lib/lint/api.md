# lib/lint/api.sh (module)

API for linting and formatting checks.

Note: structs API enforcement (rejecting raw jq/opx) lives with the module it
polices, in lib/structs/lint/api.sh.

## Public functions

### `lint__call_with_existing`

Calls <fn> with the files among <paths...> that exist, in their order, so a
scanner runs once over every file rather than once per file. A path that is
not a file is dropped, as a single-file scan drops it. With no file left,
<fn> is not called at all: an awk given no file reads stdin and waits.

Usage: lint__call_with_existing <fn> <paths...>

### `lint__indent`

  Line-level indentation check for shell sources, backed by
  lib/lint/indent_scan.awk (which exempts heredoc bodies, so doc-comments and
  embedded usage text are never policed).

  <opts>.config is the repository's lint.json: its `indent.width` is the
  required leading-space multiple (2 by default) and `indent.tabs` whether
  leading tabs are allowed (false by default). Trailing whitespace is always
  rejected.

  Usage: lint__indent <opts> <files...>

  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).

### `lint__doc_comments`

  Flags multi-line `#` comment doc-blocks that document a function -- a run of
  two or more `#` comment lines immediately above a function definition -- which
  the shell house style requires to be heredoc doc blocks, `: <<'PUB_FUN'` or
  `: <<'FUN'` per the function-label check.
  Heredoc bodies are exempt; a `# doc-comment-check: allow` marker on a block,
  or within three lines above it, exempts it.

  <opts> is an options object (see @obj). With `.added_only` true, only blocks
  whose first line was added in the staged diff are flagged -- the pre-commit
  mode that polices new code without blocking on the pre-existing backlog.

  Usage: lint__doc_comments <opts> <files...>

  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).

### `lint__awk_style`

  Flags awk that breaks the house style: an `if`/`else`/`for`/`while` body
  without braces, a wide-gap local parameter, or an unprefixed parameter that
  sits after a local. Pattern-action rules and fence/container globals are not
  findings. The scanner skips strings, regexes, and `#` comments; it is
  conservative and will miss a rare site rather than flag a literal.

  Usage: lint__awk_style <opts> <files...>

  <opts> is the run's options object; this check reads nothing from it.

  Every finding in every file is reported before the non-zero return.
  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).

### `lint__awk_early_exit`

  Flags an awk program that exits with an answer while it has input left to
  read: a bare `exit`, `exit 0` or `exit <expression>` outside BEGIN and END.
  Such a reader closes the pipe on a writer still writing, and under pipefail
  the writer's SIGPIPE fails the pipeline with 141 now and then, whatever the
  answer was. An error exit, `exit` with a non-zero number, is not a finding,
  and neither is an exit below `# early-exit-check: allow`.

  Usage: lint__awk_early_exit <opts> <files...>

  <opts> is the run's options object; this check reads nothing from it.

  Every finding in every file is reported before the non-zero return.
  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).

### `lint__ci_templates`

  Structural check for GitLab CI/CD component templates. Every template
  declares a spec.inputs block, and no job defines its own before_script --
  the bootstrap belongs to the hidden base job that every member extends, and
  a job redefining the key drops it.

  <base> names the one template allowed a before_script, spelled as a path;
  every other file is held to the rule. Which template that is, and which
  files make up the catalog, belong to the catalog rather than here, so both
  arrive as arguments.

  Usage: lint__ci_templates <base> <files...>

  Every finding in every file is reported before the non-zero return.
  Returns 0 when every file is clean, 1 otherwise (offenders printed to stderr).

### `lint__go`

  Checks Go files for formatting issues using gofmt.

  Usage: lint__go [files...]

  If no files are provided, checks all Go files under go/.
  Returns 0 if all files are formatted, 1 otherwise.

### `lint__rust`

  Checks Rust files for formatting issues using rustfmt.

  Usage: lint__rust

  Checks all Rust files in the crates workspace.
  Returns 0 if all files are formatted, 1 otherwise.

## Private functions

- `__lint__indent_scan`
- `__lint__doc_scan_files`
- `__lint__doc_index_blob`
- `__lint__doc_scan_blob`
- `__lint__doc_scan_staged`
- `__lint__doc_scan_each_staged`
- `__lint__awk_style_scan`
- `__lint__awk_early_exit_scan`
- `__lint__awk_flag`
- `__lint__template_key`
- `__lint__template_is_base`
- `__lint__template_scan`

## Constants and variables

### `__lint__DIR` (private constant)

Absolute path to this module's directory so the awk scanners resolve
regardless of the caller's cwd.

