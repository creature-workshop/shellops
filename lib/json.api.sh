#!/usr/bin/env bash

:<<'DOC'
Utility wrapper around JQ for bash readability and json string encoding consistency.

Usage: jq_get <options json str> <jq query> [default value]
DOC
function jq_get() {
  local json="$1"
  local query
  query="$(__json_api__normalize_path "$2")"
  local default="${3:-}"

  if [[ -n "$default" ]]; then
    jq -r --arg fallback "$default" "$query // \$fallback" <<< "$json"
  else
    jq -r "$query" <<< "$json"
  fi
}


:<<'DOC'
Variadic setter function for jq

Usage: jq_set "$json" '.<path1>' "val1" '.<path2>' "val2" ...
DOC
function jq_set() {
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
    path="$(__json_api__normalize_path "$1")"
    local value="$2"

    local parent
    parent="$(__json_api__parent_path "$path")"
    unexpected_type=$(__json_api__validate_path_type "$json" "$parent" "$expected_type")
    if [[ -n "$unexpected_type" ]]; then
      fatal "put: cannot set field on '$unexpected_type' at '$path'"
      return 1
    fi

    filter+="${filter:+" | "}${path} = \$v${arg_num}"
    __json_api__arg_flag args "v${arg_num}" "$value"
    shift 2
    ((arg_num++))
  done

  jq "${args[@]}" "$filter" <<< "$json"
}

:<<'DOC'
Variadic append function for jq arrays.

Usage: jq_push "$json" '{"a":1}' '{"b":2}' ...
       jq_push "$json" '.<path>' '{"a":1}' '{"b":2}' ...

When called with 2 args, appends to the root array.
When called with 3+ args, the second arg is the jq path.
DOC
function jq_push() {
  local json="$1"
  local path unexpected_type

  if [[ $# -eq 2 ]]; then
    path="."
    shift 1
  else
    path="$(__json_api__normalize_path "$2")"
    shift 2
  fi

  unexpected_type=$(__json_api__validate_path_type "$json" "$path" "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "append: expected array at '${path}', got '$unexpected_type'"
    return 1
  fi

  local filter="" args=() i=0
  while [[ $# -ge 1 ]]; do
    filter+="${filter:+" | "}${path} += [\$v${i}]"
    __json_api__arg_flag args "v${i}" "$1"
    shift
    ((i++))
  done

  jq "${args[@]}" "$filter" <<< "$json"
}

function __json_api__arg_flag() {
  local -n _arr="$1"
  local name="$2" value="$3"

  if [[ -n "$value" ]] && jq '.' <<< "$value" &>/dev/null; then
    _arr+=(--argjson "$name" "$value")
  else
    _arr+=(--arg "$name" "$value")
  fi
}

function __json_api__normalize_path() {
  local path="$1"
  if [[ "$path" != .* && "$path" != \[* ]]; then
    echo ".\"$path\""
  else
    echo "$path"
  fi
}

function __json_api__parent_path() {
  local path="$1"
  local parent="${path%.*}"
  echo "${parent:-.}"
}

function __json_api__validate_path_type() {
  local json="$1" path type_rgx="$3"
  path="$(__json_api__normalize_path "$2")"
  local target_type
  target_type="$(jq -r "${path} | type" <<< "$json" 2>/dev/null)"
  if [[ "$target_type" =~ $type_rgx ]]; then
    return 0
  else
    echo "$target_type"
    return 1
  fi
}

:<<'DOC'
  Helper function to dump a json object. Optionally accepts a filter to include/exclude keys as needed.

  Usage: jq_dump <object> [filter]
DOC
function jq_dump() {
  local object="$1"
  local filter="${2:-.}"
  jq "$filter" <<< "$object"
}

:<<'DOC'
Maps a bash function over each element of a JSON array, returning a new JSON array.

Usage: jq_map callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> transformed element JSON
DOC
function jq_map() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local result="[]"

  while IFS= read -r element; do
    local transformed
    transformed=$("$func" "$element" "${extra[@]}")
    result=$(jq_push "$result" '.' "$transformed")
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$result"
}

:<<'DOC'
Like jq_map, but passes the element index to the callback.

Usage: jq_mapi callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> transformed element JSON
DOC
function jq_mapi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local result="[]"
  local index=0

  while IFS= read -r element; do
    local transformed
    transformed=$("$func" "$element" "$index" "${extra[@]}")
    result=$(jq_push "$result" '.' "$transformed")
    ((index++))
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$result"
}

:<<'DOC'
Reduces a JSON array through a bash function, threading an accumulator.

Usage: jq_reduce callback_func "$json_array" initial_accumulator [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" [extra_args...] -> new accumulator JSON
DOC
function jq_reduce() {
  local func="$1" json_array="$2" accumulator="${3:-'{}'}"
  shift 3 2>/dev/null || shift $#
  local extra=("$@")

  while IFS= read -r element; do
    accumulator=$("$func" "$accumulator" "$element" "${extra[@]}")
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$accumulator"
}

:<<'DOC'
Like jq_reduce, but passes the element index to the callback.

Usage: jq_reducei callback_func "$json_array" initial_accumulator [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" "$index" [extra_args...] -> new accumulator JSON
DOC
function jq_reducei() {
  local func="$1" json_array="$2" accumulator="${3:-'{}'}"
  shift 3 2>/dev/null || shift $#
  local extra=("$@")
  local index=0

  while IFS= read -r element; do
    accumulator=$("$func" "$accumulator" "$element" "$index" "${extra[@]}")
    ((index++))
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$accumulator"
}

:<<'DOC'
Iterates a JSON array, calling a bash function for each element.

Unlike jq_map, this does not collect results -- use for side-effectful operations.

Usage: jq_foreach callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...]
DOC
function jq_foreach() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")

  while IFS= read -r element; do
    "$func" "$element" "${extra[@]}"
  done < <(jq -c '.[]' <<< "$json_array")
}

:<<'DOC'
Like jq_foreach, but passes the element index to the callback.

Usage: jq_foreachi callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...]
DOC
function jq_foreachi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local index=0

  while IFS= read -r element; do
    "$func" "$element" "$index" "${extra[@]}"
    ((index++))
  done < <(jq -c '.[]' <<< "$json_array")
}

:<<'DOC'
Returns the first element of a JSON array where the callback returns 0 (true).

Usage: jq_find callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.
DOC
function jq_find() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")

  while IFS= read -r element; do
    if "$func" "$element" "${extra[@]}"; then
      echo "$element"
      return
    fi
  done < <(jq -c '.[]' <<< "$json_array")

  echo "null"
}

:<<'DOC'
Like jq_find, but passes the element index to the callback.

Usage: jq_findi callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.
DOC
function jq_findi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local index=0

  while IFS= read -r element; do
    if "$func" "$element" "$index" "${extra[@]}"; then
      echo "$element"
      return
    fi
    ((index++))
  done < <(jq -c '.[]' <<< "$json_array")

  echo "null"
}

:<<'DOC'
Extracts a single field from each element of a JSON array.

Usage: jq_pluck "$json_array" '.name'
       jq_pluck "$json_array" '.user.id'
DOC
function jq_pluck() {
  local json_array="$1"
  local field
  field="$(__json_api__normalize_path "$2")"
  jq -c "[.[] | $field]" <<< "$json_array"
}

:<<'DOC'
Projects each element of a JSON array through an object constructor.

Usage: jq_project "$json_array" "{name, color, description}"
       jq_project "$json_array" "{label: .name, hex: .color}"
DOC
function jq_project() {
  local json_array="$1" projection="$2"

  if [[ ! "$projection" =~ ^\{.+\}$ ]]; then
    fatal "jq_project: expected object constructor (e.g. {name, color}), got '$projection'"
    return 1
  fi

  local unexpected_type
  unexpected_type=$(__json_api__validate_path_type "$json_array" "." "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "jq_project: expected array, got '$unexpected_type'"
    return 1
  fi

  jq -c "[.[] | $projection]" <<< "$json_array"
}

:<<'DOC'
Sums numeric values in a JSON array. Returns 0 for empty arrays.

Usage: jq_sum "$json_array"
       jq_sum "$(jq_pluck "$objects" '.score')"
DOC
function jq_sum() {
  local json_array="$1"
  local unexpected_type
  unexpected_type=$(__json_api__validate_path_type "$json_array" "." "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "jq_sum: expected array, got '$unexpected_type'"
    return 1
  fi

  jq 'add // 0' <<< "$json_array"
}

:<<'DOC'
Filters a JSON array, keeping only elements that match a jq condition.

Usage: jq_filter "$json_array" '. != null'
       jq_filter "$json_array" '.age > 18'
DOC
function jq_filter() {
  local json_array="$1" condition="$2"
  jq -c "[.[] | select($condition)]" <<< "$json_array"
}

:<<'DOC'
Returns elements present in both JSON arrays.

Usage: jq_intersect "$array_a" "$array_b"
DOC
function jq_intersect() {
  local a="$1" b="$2"
  jq -c --argjson b "$b" '[.[] | select(. as $l | $b | index($l))]' <<< "$a"
}

:<<'DOC'
Returns elements in the first JSON array that are not in the second.

Usage: jq_difference "$array_a" "$array_b"
DOC
function jq_difference() {
  local a="$1" b="$2"
  jq -c --argjson b "$b" '[.[] | select(. as $l | $b | index($l) | not)]' <<< "$a"
}

:<<'DOC'
Concatenates two JSON arrays.

Usage: jq_concat "$array_a" "$array_b"
DOC
function jq_concat() {
  local a="$1" b="$2"
  jq -c --argjson b "$b" '. + $b' <<< "$a"
}

:<<'DOC'
Shallow-merges two JSON objects. Right-side wins on key conflicts.

Usage: jq_merge "$object_a" "$object_b"
DOC
function jq_merge() {
  local a="$1" b="$2"
  jq -cn --argjson a "$a" --argjson b "$b" '$a + $b'
}

:<<'DOC'
Converts a JSON object into an array of {key, value} entries.

Usage: jq_entries "$json_object"

Returns: [{"key":"k1","value":"v1"}, ...]
DOC
function jq_entries() {
  local json="$1"
  local unexpected_type
  unexpected_type=$(__json_api__validate_path_type "$json" "." "^object$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "jq_entries: expected object, got '$unexpected_type'"
    return 1
  fi

  jq -c '[to_entries[]]' <<< "$json"
}

:<<'DOC'
Joins a JSON string array into a single string.

Usage: jq_join "\$json_array" ", "
       jq_join "\$json_array" " " '"\`\(.)\`"'

Optional third arg is a jq expression applied to each element before joining.
DOC
function jq_join() {
  local json_array="$1" separator="${2:-}" template="${3:-.}"
  jq -r --arg sep "$separator" "map($template) | join(\$sep)" <<< "$json_array"
}

:<<'DOC'
Splits a string on a delimiter and returns a JSON string array.
Defaults to newline if no delimiter is given.

Usage: jq_split "$lines"
       jq_split "a,b,c" ","
DOC
function jq_split() {
  local input="$1"
  local delimiter="${2-}"

  if [[ -z "$delimiter" ]]; then
    delimiter=$'\n'
  fi

  jq -c -R -s --arg d "$delimiter" '[rtrimstr("\n") | split($d) | .[] | select(length > 0)]' <<< "$input"
}

:<<'DOC'
Returns the JSON type of a value at the given path.

Usage: jq_typeof "$json"
       jq_typeof "$json" '.field'

Returns one of: object, array, string, number, boolean, null
DOC
function jq_typeof() {
  local json="$1"
  local path
  path="$(__json_api__normalize_path "${2:-.}")"
  jq -r "$path | type" <<< "$json"
}

:<<'DOC'
Returns true (0) if the value is neither "null" nor empty.

Usage: jq_defined "$value"
DOC
function jq_defined() {
  [[ "$1" != "null" && -n "$1" ]]
}

:<<'DOC'
Returns the length of a JSON array, object (key count), or string.

Usage: jq_len "$json"
DOC
function jq_len() {
  jq 'length' <<< "$1"
}
