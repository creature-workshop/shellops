# lib/structs/lint/api.sh (module)

Enforcement for the structs API boundary: the backend's representation must not
leak into consumer code. The checks police that one boundary, so they share the
scanners, the exemptions, and the allow-marker escape hatch:

  * raw backend commands (`jq`, `opx`) used outside the `@`-sigil verb surface
  * bare empty `[]` / `{}` literals where `@obj` / `@arr` belong
  * a bare `true` / `false` printed by hand where `@true` / `@false` belong,
    or `@succeeds` when an if/else exists only to print one
  * `-z` / `-n` asked of a value a command printed, where `@defined` belongs
  * `@let` / `@unlet` called inside `$(...)` or a pipe, where the bindings
    die with the subshell
  * a `@let` with no `@unlet` naming the same prefix and keys before its
    function's closing brace, or bound under a prefix that is not the
    function's own
  * a `case` arm made of one word a function in the same file prints, a
    literal or a constant assigned by hand, where `@enum` binds the set
  * the positional parameters grown by hand with `set -- "$@" ...`, where
    `@apply` runs a command over a struct array
  * a value held to a spelling by hand -- a `case` pattern running a
    character class across it, an anchored `grep`, a `=~` -- where a
    `@type` plugin's `is` belongs

Lives under the structs module because it guards that module's boundary --
lib/structs/** and `*.jq` script files are the only place the backend is allowed
to surface directly; @jq is the runtime escape hatch.

## Public functions

### `structs__lint__no_spelling_tests`

  Rejects a value held to a spelling by hand: a case arm whose pattern runs a
  character class naming a range or a negation across the value (`*[!0-9]*`,
  `[0-9]*`), a grep handed a
  pattern anchored at both ends and no file to read, or a bash `=~` against
  an anchored regex. That is a type written by hand, where a plugin's
  <name>_is holds the spelling once and @is_<name> asks it. A class over one
  character (`[Yy]`) or of listed punctuation, and a grep over a file, pass. Exempt: type plugins
  themselves, the structs module, `*.jq` scripts, and the interpreter/builtins
  layer (OPS-236). Under <opts>.added_only only lines the staged diff added
  are flagged; a `# structs-lint: allow` marker on, or within three lines
  above, a line exempts it.

  Usage: structs__lint__no_spelling_tests <opts> <files...>
  Returns 0 when every file is clean, 1 otherwise (offenders on stderr).

## Private functions

- `__structs__lint__is_surface`
- `__structs__lint__is_raw_backend_layer`
- `__structs__lint__is_exempt`
- `__structs__lint__is_type_plugin`
- `__structs__lint__scan_file`
- `__structs__lint__scan_staged`
- `__structs__lint__audit`
- `__structs__lint__scan_files_not_exempt`
- `__structs__lint__scan_files`
- `__structs__lint__scan_each_staged`
- `__structs__lint__scanner_for`
- `__structs__lint__no_raw_jq`
- `__structs__lint__no_empty_literals`
- `__structs__lint__no_argv_accumulation`
- `__structs__lint__no_boolean_literals`
- `__structs__lint__no_string_tests`
- `__structs__lint__no_subshell_let`
- `__structs__lint__let_pairs`
- `__structs__lint__no_enum_arms`

## Constants and variables

### `__structs__lint__DIR` (private constant)

The directory of the awk programs, absolute so the caller's cwd does not matter.

### `__structs__lint__RUNTIME` (private constant)

The scanner runtime every program is loaded with; it tracks the heredocs.

