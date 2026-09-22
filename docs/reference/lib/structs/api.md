# lib/structs/api.sh (module)

The structs API: structured-object helpers for POSIX shell.

Provides a backend-opaque, @-sigil surface (@get, @set, @map, ...) for
reading, building, and transforming structured values. The current backend
is jq over JSON strings; the encoding and engine are intentionally opaque so
the backend can change (e.g. to a native OPX reader/writer) without callers
changing. Treat values as opaque structs and pass them only through this API.

Raw `jq` outside this module is rejected by lint; the sanctioned escape hatch
for arbitrary filters is @jq.

Swapping the backend means changing two things outside these functions, and this
is where to find them: the co-located .jq filter files, and lib/structs/lint,
whose detectors recognise the backend by name (`jq`, `opx`) and its empty values
by their JSON spelling.

Each verb's fixed jq program lives in a co-located .jq file and is run via
__structs__filter; only verbs whose filter is dynamic (caller-supplied path,
condition, template, or a filter built at runtime) keep jq inline. This keeps
the backend swappable and the heavy lifting out of the shell layer.

## Public functions

### `@get`

Extracts a value from a struct by path, with optional fallback paths.

Usage:
  @get "$struct" '.name'
  @get "$struct" '.name' 'unnamed'
  @get "$struct" '.nodes' '.edges' '[]'

With two args, returns the value at the path (null if missing).
With three or more args, tries each path in order and returns the first
defined result, in one backend call however many paths there are. The last
argument is the fallback default.

### `@let`

Binds fields of a struct to shell variables in one backend call, in the
caller's shell: after it, <prefix><key> holds each key's value. A string
binds as its text, an object or array as compact JSON ready for another
verb, a number or boolean as its text, and an absent or null field as the
empty string. A quote, a newline or a dollar sign in a value binds as
written.

The prefix is the caller's __fn__ so the bindings are namespaced like
every other local, and @unlet releases them for the caller's last line.
Call it as a statement, never inside $(...), or the bindings die with the
subshell.

Keys:
  One shell name, or several joined by dots to reach a path into the
  struct, binding the segments joined by underscores: state.type binds
  <prefix>state_type. A segment missing along the way binds the empty
  string, and however deep the keys go the bind is still one call. The
  prefix must be able to begin a variable name and no two keys may bind
  one variable; anything else is refused by name, and a field so keyed
  is read with @get.

Usage:
  @let "$struct" <prefix> <key>...

  @let "$mr" __hygiene__ title state
  # __hygiene__title and __hygiene__state are set

  @let "$issue" __close__ id state.type
  # __close__id and __close__state_type are set

### `@unlet`

Releases what @let bound: unsets the variable each key names, in the
caller's shell, as the pair to its @let. The keys are spelled as they were
bound, dotted paths included.

Usage:
  @unlet <prefix> <key>...

  @unlet __hygiene__ title state
  @unlet __close__ id state.type

### `@wrap`

Encodes a bash string as a struct string value. Same as @encode_string;
pairs with @unwrap for string round-trips.

Usage: @wrap "$bash_string"

### `@true`

Construct the struct booleans.

Structs owns this representation: @typeof answers "boolean" for them and options
objects already carry them (@obj '.compact' true), so a hand-written
printf 'true' is a struct scalar spelled by hand -- the same leak as the bare []
that @arr replaced.

Usage: @true
       @false

### `@false`

*Undocumented.*

### `@null`

Construct the struct null -- the "no value" a record carries on purpose, as
distinct from a field left out. Owned here for the same reason @true/@false
are: a hand-written printf 'null' is a struct scalar spelled by hand.

Usage: @null

### `@is_zero`

Succeeds when a count is zero. One argument is the value itself; two or more
are a command and its arguments, whose answer is tested, so a test over a
command reads as the verb applied to its answer, the way @succeeds runs one.

Only the struct integer 0 is zero. The empty string, null, and a number
spelled any other way (00, 0.0) fail, as does anything a command prints that
is not exactly 0 -- a nothing is not a zero, and the caller finds that out.

Usage:
  if @is_zero "$status"; then ...
  if @is_zero @len "$packages"; then ...

### `@is_true`

Succeeds when <value> is the struct boolean true.

Only that spelling matches. Shell-truthy stand-ins (1, yes, TRUE) fail, as do
false, empty, and null.

Usage: if @is_true "$flag"; then ...

### `@is_false`

Succeeds when <value> is the struct boolean false.

Only that spelling matches. Shell-falsey stand-ins (0, empty, null) fail, as
does true.

Usage: if @is_false "$flag"; then ...

### `@not`

Prints the struct boolean opposite to <value>.

Strict in the same way @is_true and @is_false are: only those two spellings have
an opposite, and anything else fails rather than being resolved to one of them.
A lax reading would answer true for the empty string, which is the shape an
unset variable arrives in -- the one answer no caller wants to be given
confidently.

Usage: @not "$flag"

### `@equals`

Prints true when the two strings are the same, false otherwise: the shell's
`[ = ]` as a struct boolean, so an equality is a value to store and pass
rather than a status to test and forget.

Usage: @equals "$mode" --json

### `@succeeds`

Prints the struct boolean for whether <command> succeeded.

The bridge for predicates whose answer arrives as an exit status, which per
shell/return-values has to be republished as a value. Without it every such
predicate carries the same five-line if/else.

The command is taken as arguments rather than converted from $? afterwards:
under set -e a failing command aborts before the next line runs, so there is no
status left to read. `[` is an ordinary command, so a test goes straight in.
Stdin passes through, which is what a wrapped filter needs.

Usage:
  @succeeds [ "$(@get "$1" '.type' '')" = DiscussionNote ]
  printf '%s\n' "$text" | @succeeds awk -f is_quoted.awk

### `@fails`

Prints the struct boolean for whether <command> failed.

The counterpart of @succeeds for a predicate whose "yes" is the command not
succeeding -- an install check that exits non-zero on drift, a grep -q that
finds nothing. Spelling that with @succeeds leaves the reader negating the
answer at every call site, or the predicate carrying the swapped if/else.
Takes the command as arguments, and passes stdin through, for the same reasons
@succeeds does.

Usage:
  @fails "$repo/agents/install.sh" --check
  printf '%s\n' "$text" | @fails grep -q '^#'

### `@patch`

Variadic setter with PATCH semantics: a supplied value is written, an omitted
one leaves the target's field as it was.

Shell has no way to pass "absent" apart from empty, since an unset variable
expands to "", so an empty value is read as omitted rather than written. Values
are independent, so a pair cannot read one an earlier pair set.

Usage: @patch "$struct" '.<path1>' "val1" '.<path2>' "val2" ...

### `@obj`

Construct a struct object from variadic key/value pairs.

Usage: @obj '.<path1>' "val1" '.<path2>' "val2" ...

### `@option`

Reads an option from an options object by bare key, falling back to <default>
when the key is absent or null.

This is the reader half of the options-object pattern: callers build an options
object with @obj (e.g. @obj '.arrays' union) and read individual toggles here,
so a verb's switches stay in one named, defaulted place as they grow.

Usage: @option "$opts" "<key>" "<default>"

### `@option_is`

Predicate for the options-object pattern: succeeds when the option at <key>
equals <value>. An absent or null option never matches.

Usage:
  if @option_is "$opts" arrays union; then ...

### `@arr`

Construct a struct array from variadic elements.

A bare `@arr` is the empty-array constructor, so the zero-argument call is
intended rather than a forgotten "$@" -- hence the SC2120 waiver, which also
silences SC2119 at those call sites.

Usage: @arr "val1" "val2" ...

### `@dump`

  Dumps a struct (pretty-printed). Optionally accepts a filter to include/exclude keys.

  Usage: @dump <struct> [filter]

### `@map`

Maps a bash function over each element of a struct array, returning a new array.

Usage: @map callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> transformed element

### `@mapi`

Like @map, but passes the element index to the callback.

Usage: @mapi callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> transformed element

### `@reduce`

Reduces a struct array through a bash function, threading an accumulator.

Usage: @reduce callback_func "$array" [initial_accumulator] [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" [extra_args...] -> new accumulator

  Omitting the accumulator seeds it with an empty array. A reduce that folds
  into an object passes "$(@obj)" instead.

### `@reducei`

Like @reduce, but passes the element index to the callback.

Usage: @reducei callback_func "$array" [initial_accumulator] [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" "$index" [extra_args...] -> new accumulator

  Omitting the accumulator seeds it with an empty array. A reduce that folds
  into an object passes "$(@obj)" instead.

### `@apply`

Runs a command with the elements of a struct string array appended to its
arguments, and returns the command's own status.

Unlike @foreach, the command runs once, seeing the whole array as argv --
what a command that takes a variable file list wants.

Usage: @apply command [fixed_args...] "$array"

  @apply git add -- "$files"
runs: git add -- <element>...

### `@foreach`

Iterates a struct array, calling a bash function for each element.

Unlike @map, this does not collect results -- use for side-effectful operations.

Usage: @foreach callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...]

### `@foreachi`

Like @foreach, but passes the element index to the callback.

Usage: @foreachi callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...]

### `@find`

Returns the first element of a struct array where the callback returns 0 (true).

Usage: @find callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.

### `@findi`

Like @find, but passes the element index to the callback.

Usage: @findi callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.

### `@any`

Prints the struct boolean for whether the callback returns 0 (true) for at
least one element of a struct array. An empty array answers false.

Usage: @any callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> return 0 for match, non-zero to skip

### `@all`

Prints the struct boolean for whether the callback returns 0 (true) for every
element of a struct array. An empty array answers true.

Usage: @all callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> return 0 for match, non-zero to skip

### `@pluck`

Extracts a single field from each element of a struct array.

Usage: @pluck "$array" '.name'
       @pluck "$array" '.user.id'

### `@project`

Projects each element of a struct array through an object constructor.

Usage: @project "$array" "{name, color, description}"
       @project "$array" "{label: .name, hex: .color}"

### `@filter`

Filters a struct array, keeping only elements that match a condition.

Usage: @filter "$array" '. != null'
       @filter "$array" '.age > 18'

### `@merge`

Shallow-merges two struct objects. Right-side wins on key conflicts.

An optional options object tunes how same-key arrays combine via its "arrays"
setting ("replace" (default) | "concat" | "union"); omit it for right-wins.

Usage:
  @merge "$object_a" "$object_b"
  @merge "$object_a" "$object_b" "$(@obj '.arrays' union)"

### `@deepmerge`

Recursively merges two struct objects: nested objects are merged, while
right-side scalars win. With the default options this matches jq's `*`.

An optional options object tunes how same-key arrays combine via its "arrays"
setting ("replace" (default) | "concat" | "union"), at any nesting depth.

Usage:
  @deepmerge "$object_a" "$object_b"
  @deepmerge "$object_a" "$object_b" "$(@obj '.arrays' union)"

### `@flatten`

Flattens a nested tree object -- name -> node where a node may nest a child tree
under <child-key> -- into a flat map keyed by the dot-joined path from the root
("lib", "lib.areas", "engine.ast"). Each value is its node with the child key
removed; parents precede their descendants. The dotted keys carry the ancestry,
so a caller resolves any inheritance from them. The separator defaults to ".".

Usage:
  @flatten "$tree" "areas"
  @flatten "$tree" "children" "/"

### `@typeof`

Returns the type of a value at the given path.

Usage: @typeof "$struct"
       @typeof "$struct" '.field'

Returns one of: object, array, string, number, boolean, null

### `@from_codeblock`

Parses a struct from text that may be wrapped in a markdown code fence: trims
whitespace, tries to parse directly, then strips one fence (``` or ```lang ...)
and parses the inner body. Prints compact output on success.

Inverse of @to_codeblock for well-formed inputs.

Fails if no valid struct value remains after normalization.

Usage: @from_codeblock "$text"

### `@from_yaml`

Parses a struct from yaml text, the compact struct every other verb takes.
The yaml is read through yq, which ops.lock provisions; the awk backend has
no yaml reader, so this verb needs yq under either backend.

Fails when the text is not yaml.

Usage: @from_yaml "$text"

### `@to_codeblock`

Wraps a valid struct in a markdown fenced block. Pretty-prints before wrapping.
Fails if the input is not a valid struct.

Optional second argument is the fence language tag (default when omitted:
json). Pass "" as the second argument for an opening fence with no language.

Usage: @to_codeblock "$struct"
       @to_codeblock "$struct" "yaml"
       @to_codeblock "$struct" ""

### `@load`

Reads a JSON file from disk, validates it against a JSON Schema file, and echoes
the struct as compact JSON. Returns non-zero when the file is missing, the
content is not valid JSON, or schema validation fails.

Usage: @load "$data_file" "$schema_file"

### `@validate`

Validates a struct value against a JSON Schema file. Cross-document $refs in
the schema resolve against files relative to the schema file's directory.
Returns 0 on success, 1 on failure with every validation error on stderr, one
per line, so a malformed value can be fixed in one pass rather than one
error at a time.

Usage: @validate "$struct" "$schema_file"

### `@defined`

Returns true (0) if the value is neither "null" nor empty.

Usage: @defined "$value"

### `@empty`

Succeeds when a struct array or object has no elements. Reads as a sentence at
the call site, where the length compared with 0 does not:

  if @empty "$packages"; then

Only a collection can be empty: null, a scalar, or a bash string that is not a
struct is a type error, reported and returned as 2, so an absent value never
passes for an empty one.

Usage: @empty "$struct"

### `@jq`

Backend escape hatch: runs a .jq script file against an input struct, returning
compact output. Supports extra jq flags (e.g. --arg, --argjson) for
parameterized scripts. This is the sanctioned place for arbitrary filters the
verb surface doesn't expose -- and the one verb that intentionally names the
backend (a future OPX backend would get its own @opx hatch).

External filters may include a concern of the structs jq module library,
`include "array"` and the like: its dir is always on the jq search path here.

A filter that exits non-zero produced no answer, so this reports the failure
and returns that status rather than printing nothing: an empty result is a
value a caller will happily carry on with, and the failure would vanish.

Usage:
  @jq "$script_file" "$struct"
  @jq "$script_file" "$struct" --arg name "value"

### `@awk`

Runs awk program $1 over stdin with the structs JSON runtime loaded ahead of
it, so a program that emits JSON spells a string with json_encode_string the
way structs does and the two never disagree on an escape. Extra arguments
reach awk as they are, so a -v assignment or an input file may follow.

Usage:
  @awk "$program_file" < input
  @awk "$program_file" -v name=value < input

## Private functions

- `__structs__query_raw`
- `__structs__jq__query_raw`
- `__structs__query_type`
- `__structs__jq__query_type`
- `__structs__query_first`
- `__structs__jq__query_first`
- `__structs__filter`
- `__structs__normalize_path`
- `__structs__parent_path`
- `__structs__validate_path_type`
- `__structs__is_json`
- `__structs__jq__is_json`
- `__structs__arg_flag`
- `__structs__each`
- `__structs__jq__each`
- `__structs__collect`
- `__structs__jq__collect`
- `__structs__call`
- `__structs__call_indexed`
- `__structs__require_key`
- `__structs__key_name`
- `__structs__require_keys`
- `__structs__require_keys__unclaimed`
- `__structs__require_prefix`
- `__structs__jq__let`
- `__structs__jq__unwrap`
- `__structs__jq__scalar`
- `__structs__fits_argv`
- `__structs__jq__bind`
- `__structs__jq__bind_argv`
- `__structs__jq__bind_file`
- `__structs__jq__spill_dir`
- `__structs__jq__unspill`
- `__structs__jq__set`
- `__structs__jq__push`
- `__structs__jq__last`
- `__structs__jq__first`
- `__structs__jq__pop`
- `__structs__jq__shift`
- `__structs__require_root_type`
- `__structs__require_valid`
- `__structs__warn_take_overrun`
- `__structs__take_guard`
- `__structs__jq__take`
- `__structs__jq__compact`
- `__structs__jq__sum`
- `__structs__jq__intersect`
- `__structs__jq__difference`
- `__structs__jq__concat`
- `__structs__jq__unique`
- `__structs__jq__entries`
- `__structs__jq__keys`
- `__structs__jq__values`
- `__structs__jq__join`
- `__structs__split_delimiter`
- `__structs__jq__split`
- `__structs__jq__is_valid`
- `__structs__read_schema_doc`
- `__structs__pending_ref_keys`
- `__structs__absorb_ref_doc`
- `__structs__ref_documents`
- `__structs__jq__encode_string`
- `__structs__jq__len`

## Constants and variables

### `__structs__DIR` (private constant)

Absolute path to this module's directory. POSIX sh has no $BASH_SOURCE, so we
derive it from SHELLOPS_DIR, which .envrc exports (from its own location) just
before sourcing this file -- it always tracks the real install location, even
when callers relocate the tree (e.g. install tests).

### `__structs__JQLIB` (private constant)

The importable jq module library, one DEFS-ONLY file per concern (array,
text, let, merge, flatten). Passed to jq via -L so backend program files and
external @jq filters can `include "array"` and the like. The -L search-path
flag is the reliable import mechanism on jq 1.8; relative
`include {search:"$ORIGIN"}` is broken there.

