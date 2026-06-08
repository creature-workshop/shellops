#!/usr/bin/env bash

:<<'DOC'
The structs API: structured-object helpers for bash.

Provides a backend-opaque, @-sigil surface (@get, @set, @map, ...) for
reading, building, and transforming structured values. The current backend
is jq over JSON strings; the encoding and engine are intentionally opaque so
the backend can change (e.g. to a native OPX reader/writer) without callers
changing. Treat values as opaque structs and pass them only through this API.

Raw `jq` outside this module is rejected by lint; the sanctioned escape hatch
for arbitrary filters is @jq.

Each verb's fixed jq program lives in a co-located .jq file and is run via
__structs__filter; only verbs whose filter is dynamic (caller-supplied path,
condition, template, or a filter built at runtime) keep jq inline. This keeps
the backend swappable and the heavy lifting out of the shell layer.
DOC

# Absolute path to this module's directory, captured at source time so backend
# filters resolve even when callers relocate SHELLOPS_DIR (e.g. install tests).
__structs__DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The importable jq module library (DEFS-ONLY structs.jq lives here). Passed to
# jq via -L so backend program files and external @jq filters can resolve
# `include "structs"`. The -L search-path flag is the reliable import mechanism
# on jq 1.8; relative `include {search:"$ORIGIN"}` is broken there.
__structs__JQLIB="$__structs__DIR/jq"

# Runs a co-located backend filter. Flags/args ($@ after the script name) pass
# straight through to jq; input, if any, comes from stdin. The structs module
# library is on the jq search path so filters can `include "structs"`.
function __structs__filter() {
  local script="$1"
  shift
  jq -L "$__structs__JQLIB" "$@" -f "$__structs__DIR/$script"
}

# Wraps a bare key in quoted-index form (foo -> ."foo") so keys with hyphens or
# dots work; paths already starting with . or [ pass through untouched.
function __structs__normalize_path() {
  local path="$1"
  if [[ "$path" != .* && "$path" != \[* ]]; then
    echo ".\"$path\""
  else
    echo "$path"
  fi
}

# Drops the last path segment, yielding the parent path (root "." when none).
function __structs__parent_path() {
  local path="$1"
  local parent="${path%.*}"
  echo "${parent:-.}"
}

# Echoes the jq type at <path> in <json> and returns non-zero unless it matches
# <type_rgx>; used to guard mutations against the wrong container type.
function __structs__validate_path_type() {
  local json="$1" path type_rgx="$3"
  path="$(__structs__normalize_path "$2")"
  local target_type
  target_type="$(jq -r "${path} | type" <<< "$json" 2>/dev/null)"
  if [[ "$target_type" =~ $type_rgx ]]; then
    return 0
  else
    echo "$target_type"
    return 1
  fi
}

# Appends a jq arg pair to array <_arr> (passed by nameref): --argjson when
# <value> parses as JSON, --arg otherwise, so @set/@push accept typed values
# and plain strings alike.
function __structs__arg_flag() {
  local -n _arr="$1"
  local name="$2" value="$3"

  if [[ -n "$value" ]] && jq '.' <<< "$value" &>/dev/null; then
    _arr+=(--argjson "$name" "$value")
  else
    _arr+=(--arg "$name" "$value")
  fi
}

:<<'DOC'
Extracts a value from a struct by path, with optional fallback paths.

Usage:
  @get "$struct" '.name'
  @get "$struct" '.name' 'unnamed'
  @get "$struct" '.nodes' '.edges' '[]'

With two args, returns the value at the path (null if missing).
With three or more args, tries each path in order and returns the first
non-null result. The last argument is the fallback default.
DOC
function @get() {
  local json="$1"
  shift

  if [[ $# -eq 1 ]]; then
    local query
    query="$(__structs__normalize_path "$1")"
    jq -r "$query" <<< "$json"
    return
  fi

  local args=("$@")
  local default="${args[-1]}"
  unset 'args[-1]'

  for path in "${args[@]}"; do
    local query value
    query="$(__structs__normalize_path "$path")"
    value="$(jq -r "$query" <<< "$json")"
    if @defined "$value"; then
      echo "$value"
      return
    fi
  done

  echo "$default"
}

:<<'DOC'
Decodes a single struct value to raw shell text. Strings are emitted verbatim
(unquoted); by default structured values pretty-print like `jq -r '.'`.

Typical use: lines from @foreach / @reduce over array elements, where each
string element is still JSON-quoted (e.g. "repo-name" -> repo-name).

An optional options object tunes the output via its "compact" setting (default
false): when true, structured values (objects, arrays) render as compact
single-line JSON while strings still pass through verbatim -- a value's natural
one-line text form, e.g. for dropping into a template.

Usage:
  @unwrap "$fragment"
  @unwrap "$struct" "$(@obj '.compact' true)"
DOC
function @unwrap() {
  local json="$1" opts="${2:-}"
  if [[ -z "$opts" ]]; then opts='{}'; fi
  __structs__filter unwrap.jq -r --argjson opts "$opts" <<< "$json"
}

:<<'DOC'
Reads a field coerced to a single scalar string: arrays yield their first
element, strings pass through, null/missing yield "", and anything else is
stringified. Path defaults to the root.

Usage:
  @scalar "$struct"
  @scalar "$struct" '.field'
DOC
function @scalar() {
  local json="$1"
  local query
  query="$(__structs__normalize_path "${2:-.}")"
  jq -c "$query" <<< "$json" | __structs__filter scalar.jq -r
}

:<<'DOC'
Encodes a bash string as a struct string value. Same as @encode_string;
pairs with @unwrap for string round-trips.

Usage: @wrap "$bash_string"
DOC
function @wrap() {
  @encode_string "$1"
}

:<<'DOC'
Variadic setter.

Usage: @set "$struct" '.<path1>' "val1" '.<path2>' "val2" ...
DOC
function @set() {
  local json="$1"
  local expected_type="^(null|object|array)$"
  shift

  local filter=""
  local args=()
  local arg_num=0

  # Validate the variadic paths against original $json object and
  # build up arguments and query one key/value pair at a time.
  # Note: This runs all set operations at once, so key/value pairs cannot
  # depend on one-another.
  while [[ $# -ge 2 ]]; do
    local unexpected_type
    local path
    path="$(__structs__normalize_path "$1")"
    local value="$2"

    local parent
    parent="$(__structs__parent_path "$path")"
    unexpected_type=$(__structs__validate_path_type "$json" "$parent" "$expected_type")
    if [[ -n "$unexpected_type" ]]; then
      fatal "put: cannot set field on '$unexpected_type' at '$path'"
      return 1
    fi

    filter+="${filter:+" | "}${path} = \$v${arg_num}"
    __structs__arg_flag args "v${arg_num}" "$value"
    shift 2
    arg_num=$((arg_num + 1))
  done

  jq "${args[@]}" "$filter" <<< "$json"
}

:<<'DOC'
Construct a struct object from variadic key/value pairs.

Usage: @obj '.<path1>' "val1" '.<path2>' "val2" ...
DOC
function @obj() {
  @set '{}' "$@"
}

:<<'DOC'
Reads an option from an options object by bare key, falling back to <default>
when the key is absent or null.

This is the reader half of the options-object pattern: callers build an options
object with @obj (e.g. @obj '.arrays' union) and read individual toggles here,
so a verb's switches stay in one named, defaulted place as they grow.

Usage: @option "$opts" "<key>" "<default>"
DOC
function @option() {
  @get "$1" "$2" "${3:-}"
}

:<<'DOC'
Predicate for the options-object pattern: succeeds when the option at <key>
equals <value>. An absent or null option never matches.

Usage:
  if @option_is "$opts" arrays union; then ...
DOC
function @option_is() {
  [[ "$(@get "$1" "$2" "")" == "${3:-}" ]]
}

:<<'DOC'
Construct a struct array from variadic elements.

Usage: @arr "val1" "val2" ...
DOC
function @arr() {
  if [[ $# -eq 0 ]]; then
    echo '[]'
    return
  fi
  @push '[]' '.' "$@"
}

:<<'DOC'
Variadic append for struct arrays.

Usage: @push "$struct" '{"a":1}' '{"b":2}' ...
       @push "$struct" '.<path>' '{"a":1}' '{"b":2}' ...

When called with 2 args, appends to the root array.
When called with 3+ args, the second arg is the path.
DOC
function @push() {
  local json="$1"
  local path unexpected_type

  if [[ $# -eq 2 ]]; then
    path="."
    shift 1
  else
    path="$(__structs__normalize_path "$2")"
    shift 2
  fi

  unexpected_type=$(__structs__validate_path_type "$json" "$path" "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "append: expected array at '${path}', got '$unexpected_type'"
    return 1
  fi

  local filter="" args=() i=0
  while [[ $# -ge 1 ]]; do
    filter+="${filter:+" | "}${path} += [\$v${i}]"
    __structs__arg_flag args "v${i}" "$1"
    shift
    i=$((i + 1))
  done

  jq "${args[@]}" "$filter" <<< "$json"
}

:<<'DOC'
Returns the last element of a struct array.

Usage: @last "$array"
DOC
function @last() {
  local json_array="$1"
  __structs__filter last.jq -c <<< "$json_array"
}

:<<'DOC'
Returns the first element of a struct array.

Usage: @first "$array"
DOC
function @first() {
  local json_array="$1"
  __structs__filter first.jq -c <<< "$json_array"
}

:<<'DOC'
Removes and returns the last element of a struct array.

Outputs two lines: the removed element, then the remaining array.
Capture with: read -r element && read -r rest

Usage:
  { read -r elem; read -r rest; } < <(@pop "$array")
DOC
function @pop() {
  local json_array="$1"
  __structs__filter last.jq -c <<< "$json_array"
  __structs__filter init.jq -c <<< "$json_array"
}

:<<'DOC'
Removes and returns the first element of a struct array.

Outputs two lines: the removed element, then the remaining array.

Usage:
  { read -r elem; read -r rest; } < <(@shift "$array")
DOC
function @shift() {
  local json_array="$1"
  __structs__filter first.jq -c <<< "$json_array"
  __structs__filter rest.jq -c <<< "$json_array"
}

:<<'DOC'
Returns the first N elements of a struct array.

If N exceeds the array length, returns the whole array. If N is 0, returns [].

Usage: @take "$array" "$n"
DOC
function @take() {
  local json_array="$1" n="$2"
  local unexpected_type

  if [[ ! "$n" =~ ^[0-9]+$ ]]; then
    fatal "@take: n must be a non-negative integer, got '$n'"
    return 1
  fi

  unexpected_type=$(__structs__validate_path_type "$json_array" "." "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "@take: expected array, got '$unexpected_type'"
    return 1
  fi

  local length
  length="$(__structs__filter len.jq -r <<< "$json_array")"
  if (( n > length )); then
    warn "@take: requested $n elements but array only has $length"
  fi

  __structs__filter take.jq -c --argjson _end "$n" <<< "$json_array"
}

:<<'DOC'
  Dumps a struct (pretty-printed). Optionally accepts a filter to include/exclude keys.

  Usage: @dump <struct> [filter]
DOC
function @dump() {
  local object="$1"
  local filter="${2:-.}"
  jq "$filter" <<< "$object"
}

:<<'DOC'
Returns compact single-line form. Fails if the input is not a valid struct.

Usage: @compact "$struct"
DOC
function @compact() {
  local json="$1"

  if ! @is_valid "$json"; then
    fatal "@compact: invalid struct"
    return 1
  fi

  jq -c '.' <<< "$json"
}

:<<'DOC'
Maps a bash function over each element of a struct array, returning a new array.

Usage: @map callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> transformed element
DOC
function @map() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local result="[]"

  while IFS= read -r element; do
    local transformed
    transformed=$("$func" "$element" "${extra[@]}")
    result=$(@push "$result" '.' "$transformed")
  done < <(__structs__filter each.jq -c <<< "$json_array")

  echo "$result"
}

:<<'DOC'
Like @map, but passes the element index to the callback.

Usage: @mapi callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> transformed element
DOC
function @mapi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local result="[]"
  local index=0

  while IFS= read -r element; do
    local transformed
    transformed=$("$func" "$element" "$index" "${extra[@]}")
    result=$(@push "$result" '.' "$transformed")
    index=$((index + 1))
  done < <(__structs__filter each.jq -c <<< "$json_array")

  echo "$result"
}

:<<'DOC'
Reduces a struct array through a bash function, threading an accumulator.

Usage: @reduce callback_func "$array" initial_accumulator [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" [extra_args...] -> new accumulator
DOC
function @reduce() {
  local func="$1" json_array="$2" accumulator="${3:-'{}'}"
  shift 3 2>/dev/null || shift $#
  local extra=("$@")

  while IFS= read -r element; do
    accumulator=$("$func" "$accumulator" "$element" "${extra[@]}")
  done < <(__structs__filter each.jq -c <<< "$json_array")

  echo "$accumulator"
}

:<<'DOC'
Like @reduce, but passes the element index to the callback.

Usage: @reducei callback_func "$array" initial_accumulator [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" "$index" [extra_args...] -> new accumulator
DOC
function @reducei() {
  local func="$1" json_array="$2" accumulator="${3:-'{}'}"
  shift 3 2>/dev/null || shift $#
  local extra=("$@")
  local index=0

  while IFS= read -r element; do
    accumulator=$("$func" "$accumulator" "$element" "$index" "${extra[@]}")
    index=$((index + 1))
  done < <(__structs__filter each.jq -c <<< "$json_array")

  echo "$accumulator"
}

:<<'DOC'
Iterates a struct array, calling a bash function for each element.

Unlike @map, this does not collect results -- use for side-effectful operations.

Usage: @foreach callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...]
DOC
function @foreach() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")

  while IFS= read -r element; do
    "$func" "$element" "${extra[@]}" || return $?
  done < <(__structs__filter each.jq -c <<< "$json_array")
}

:<<'DOC'
Like @foreach, but passes the element index to the callback.

Usage: @foreachi callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...]
DOC
function @foreachi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local index=0

  while IFS= read -r element; do
    "$func" "$element" "$index" "${extra[@]}"
    index=$((index + 1))
  done < <(__structs__filter each.jq -c <<< "$json_array")
}

:<<'DOC'
Returns the first element of a struct array where the callback returns 0 (true).

Usage: @find callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.
DOC
function @find() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")

  while IFS= read -r element; do
    if "$func" "$element" "${extra[@]}"; then
      echo "$element"
      return
    fi
  done < <(__structs__filter each.jq -c <<< "$json_array")

  echo "null"
}

:<<'DOC'
Like @find, but passes the element index to the callback.

Usage: @findi callback_func "$array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.
DOC
function @findi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local index=0

  while IFS= read -r element; do
    if "$func" "$element" "$index" "${extra[@]}"; then
      echo "$element"
      return
    fi
    index=$((index + 1))
  done < <(__structs__filter each.jq -c <<< "$json_array")

  echo "null"
}

:<<'DOC'
Extracts a single field from each element of a struct array.

Usage: @pluck "$array" '.name'
       @pluck "$array" '.user.id'
DOC
function @pluck() {
  local json_array="$1"
  local field
  field="$(__structs__normalize_path "$2")"
  jq -c "[.[] | $field]" <<< "$json_array"
}

:<<'DOC'
Projects each element of a struct array through an object constructor.

Usage: @project "$array" "{name, color, description}"
       @project "$array" "{label: .name, hex: .color}"
DOC
function @project() {
  local json_array="$1" projection="$2"

  if [[ ! "$projection" =~ ^\{.+\}$ ]]; then
    fatal "@project: expected object constructor (e.g. {name, color}), got '$projection'"
    return 1
  fi

  local unexpected_type
  unexpected_type=$(__structs__validate_path_type "$json_array" "." "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "@project: expected array, got '$unexpected_type'"
    return 1
  fi

  jq -c "[.[] | $projection]" <<< "$json_array"
}

:<<'DOC'
Sums numeric values in a struct array. Returns 0 for empty arrays.

Usage: @sum "$array"
       @sum "$(@pluck "$objects" '.score')"
DOC
function @sum() {
  local json_array="$1"
  local unexpected_type
  unexpected_type=$(__structs__validate_path_type "$json_array" "." "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "@sum: expected array, got '$unexpected_type'"
    return 1
  fi

  __structs__filter sum.jq <<< "$json_array"
}

:<<'DOC'
Filters a struct array, keeping only elements that match a condition.

Usage: @filter "$array" '. != null'
       @filter "$array" '.age > 18'
DOC
function @filter() {
  local json_array="$1" condition="$2"
  jq -c "[.[] | select($condition)]" <<< "$json_array"
}

:<<'DOC'
Returns elements present in both struct arrays.

Usage: @intersect "$array_a" "$array_b"
DOC
function @intersect() {
  local a="$1" b="$2"
  __structs__filter intersect.jq -c --argjson b "$b" <<< "$a"
}

:<<'DOC'
Returns elements in the first struct array that are not in the second.

Usage: @difference "$array_a" "$array_b"
DOC
function @difference() {
  local a="$1" b="$2"
  __structs__filter difference.jq -c --argjson b "$b" <<< "$a"
}

:<<'DOC'
Concatenates two struct arrays.

Usage: @concat "$array_a" "$array_b"
DOC
function @concat() {
  local a="$1" b="$2"
  # Stream both arrays through stdin (slurped) rather than passing one via
  # --argjson on argv: large arrays (e.g. a fully paginated comment list)
  # can exceed ARG_MAX and make jq fail with "Argument list too long".
  __structs__filter concat.jq -cs <<< "$(printf '%s\n%s' "$a" "$b")"
}

:<<'DOC'
Returns a struct array with duplicate elements removed (and sorted, per jq's
`unique`).

Usage: @unique "$array"
DOC
function @unique() {
  __structs__filter unique.jq -c <<< "$1"
}

:<<'DOC'
Shallow-merges two struct objects. Right-side wins on key conflicts.

An optional options object tunes how same-key arrays combine via its "arrays"
setting ("replace" (default) | "concat" | "union"); omit it for right-wins.

Usage:
  @merge "$object_a" "$object_b"
  @merge "$object_a" "$object_b" "$(@obj '.arrays' union)"
DOC
function @merge() {
  local a="$1" b="$2" opts="${3:-}"
  if [[ -z "$opts" ]]; then opts='{}'; fi
  __structs__filter merge.jq -cn \
    --argjson a "$a" --argjson b "$b" --argjson opts "$opts" --arg depth shallow
}

:<<'DOC'
Recursively merges two struct objects: nested objects are merged, while
right-side scalars win. With the default options this matches jq's `*`.

An optional options object tunes how same-key arrays combine via its "arrays"
setting ("replace" (default) | "concat" | "union"), at any nesting depth.

Usage:
  @deepmerge "$object_a" "$object_b"
  @deepmerge "$object_a" "$object_b" "$(@obj '.arrays' union)"
DOC
function @deepmerge() {
  local a="$1" b="$2" opts="${3:-}"
  if [[ -z "$opts" ]]; then opts='{}'; fi
  __structs__filter merge.jq -cn \
    --argjson a "$a" --argjson b "$b" --argjson opts "$opts" --arg depth deep
}

:<<'DOC'
Converts a struct object into an array of {key, value} entries.

Usage: @entries "$object"

Returns: [{"key":"k1","value":"v1"}, ...]
DOC
function @entries() {
  local json="$1"
  local unexpected_type
  unexpected_type=$(__structs__validate_path_type "$json" "." "^object$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "@entries: expected object, got '$unexpected_type'"
    return 1
  fi

  __structs__filter entries.jq -c <<< "$json"
}

:<<'DOC'
Returns a struct array of an object's keys (sorted), or an array's indices.

Usage: @keys "$object"
DOC
function @keys() {
  __structs__filter keys.jq -c <<< "$1"
}

:<<'DOC'
Returns a struct array of an object's values (or an array's elements).

Usage: @values "$object"
DOC
function @values() {
  __structs__filter values.jq -c <<< "$1"
}

:<<'DOC'
Joins a struct string array into a single string.

Usage: @join "\$array" ", "
       @join "\$array" " " '"\`\(.)\`"'

Optional third arg is a jq expression applied to each element before joining.
DOC
function @join() {
  local json_array="$1" separator="${2:-}" template="${3:-.}"
  jq -r --arg sep "$separator" "map($template) | join(\$sep)" <<< "$json_array"
}

:<<'DOC'
Splits a string on a delimiter and returns a struct string array.
Defaults to newline if no delimiter is given.

Usage: @split "$lines"
       @split "a,b,c" ","
DOC
function @split() {
  local input="$1"
  local delimiter="${2-}"

  if [[ -z "$delimiter" ]]; then
    delimiter=$'\n'
  fi

  __structs__filter split.jq -c -R -s --arg d "$delimiter" <<< "$input"
}

:<<'DOC'
Returns the type of a value at the given path.

Usage: @typeof "$struct"
       @typeof "$struct" '.field'

Returns one of: object, array, string, number, boolean, null
DOC
function @typeof() {
  local json="$1"
  local path
  path="$(__structs__normalize_path "${2:-.}")"
  jq -r "$path | type" <<< "$json"
}

:<<'DOC'
Returns 0 if the string parses as a single valid struct value (object, array,
string, number, boolean, or null). Returns 1 on parse failure.

Unlike `jq -e .`, root `null` is accepted.

Usage: @is_valid "$string"
DOC
function @is_valid() {
  __structs__filter is_valid.jq -e <<< "$1" >/dev/null 2>&1
}

:<<'DOC'
Parses a struct from text that may be wrapped in a markdown code fence: trims
whitespace, tries to parse directly, then strips one fence (``` or ```lang ...)
and parses the inner body. Prints compact output on success.

Inverse of @to_codeblock for well-formed inputs.

Fails if no valid struct value remains after normalization.

Usage: @from_codeblock "$text"
DOC
function @from_codeblock() {
  local text="$1"
  __structs__filter from_codeblock.jq -c -Rs <<< "$text"
}

:<<'DOC'
Wraps a valid struct in a markdown fenced block. Pretty-prints before wrapping.
Fails if the input is not a valid struct.

Optional second argument is the fence language tag (default when omitted:
json). Pass "" as the second argument for an opening fence with no language.

Usage: @to_codeblock "$struct"
       @to_codeblock "$struct" "yaml"
       @to_codeblock "$struct" ""
DOC
function @to_codeblock() {
  local json="$1"
  local lang="${2-json}"
  local formatted

  formatted="$(@dump "$json")" || return 1

  if [[ -n "$lang" ]]; then
    # shellcheck disable=SC2016
    printf '```%s\n%s\n```\n' "$lang" "$formatted"
  else
    # shellcheck disable=SC2016
    printf '```\n%s\n```\n' "$formatted"
  fi
}

:<<'DOC'
Reads a JSON file from disk, validates it against a JSON Schema file, and echoes
the struct as compact JSON. Returns non-zero when the file is missing, the
content is not valid JSON, or schema validation fails.

Usage: @load "$data_file" "$schema_file"
DOC
function @load() {
  local data_file="$1" schema_file="$2"

  if [[ ! -f "$data_file" ]]; then
    error "@load: data file not found: $data_file"
    return 1
  fi

  local json
  json="$(cat "$data_file")" || return 1

  if ! @is_valid "$json"; then
    error "@load: invalid JSON in $data_file"
    return 1
  fi

  @validate "$json" "$schema_file" || return 1

  @compact "$json"
}

:<<'DOC'
Validates a struct value against a JSON Schema file. Returns 0 on success, 1 on
failure with diagnostic on stderr.

Usage: @validate "$struct" "$schema_file"
DOC
function @validate() {
  local json="$1" schema_file="$2"

  if [[ ! -f "$schema_file" ]]; then
    echo "@validate: schema file not found: $schema_file" >&2
    return 1
  fi

  local schema
  schema=$(<"$schema_file")

  jq -n --argjson data "$json" --argjson schema "$schema" \
    -f "$SHELLOPS_DIR/lib/jsonschema.jq" >/dev/null
}

:<<'DOC'
Encodes a bash string as a struct string value (quoted, escaped). @wrap
delegates here.

Usage: @encode_string "$bash_string"
DOC
function @encode_string() {
  __structs__filter encode_string.jq -n --arg v "$1"
}

:<<'DOC'
Returns true (0) if the value is neither "null" nor empty.

Usage: @defined "$value"
DOC
function @defined() {
  [[ "$1" != "null" && -n "$1" ]]
}

:<<'DOC'
Returns the length of a struct array, object (key count), or string.

Usage: @len "$struct"
DOC
function @len() {
  __structs__filter len.jq <<< "$1"
}

:<<'DOC'
Backend escape hatch: runs a .jq script file against an input struct, returning
compact output. Supports extra jq flags (e.g. --arg, --argjson) for
parameterized scripts. This is the sanctioned place for arbitrary filters the
verb surface doesn't expose -- and the one verb that intentionally names the
backend (a future OPX backend would get its own @opx hatch).

External filters may `include "structs"` to reuse the structs jq module
library: the structs lib dir is always on the jq search path here.

Usage:
  @jq "$script_file" "$struct"
  @jq "$script_file" "$struct" --arg name "value"
DOC
function @jq() {
  local script_file="$1" json="$2"
  shift 2
  jq -L "$__structs__JQLIB" -c "$@" -f "$script_file" <<< "$json"
}
