#!/usr/bin/env bash

:<<'DOC'
Utility wrapper around JQ for bash readability and json string encoding consistency.

Usage: jget <options json str> <jq query> [default value]
DOC
function jget() {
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

Usage: jset "$json" '.<path1>' "val1" '.<path2>' "val2" ...
DOC
function jset() {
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

Usage: jpush "$json" '{"a":1}' '{"b":2}' ...
       jpush "$json" '.<path>' '{"a":1}' '{"b":2}' ...

When called with 2 args, appends to the root array.
When called with 3+ args, the second arg is the jq path.
DOC
function jpush() {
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

  Usage: jdump <object> [filter]
DOC
function jdump() {
  local object="$1"
  local filter="${2:-.}"
  jq "$filter" <<< "$object"
}

:<<'DOC'
Maps a bash function over each element of a JSON array, returning a new JSON array.

Usage: jmap callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> transformed element JSON
DOC
function jmap() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local result="[]"

  while IFS= read -r element; do
    local transformed
    transformed=$("$func" "$element" "${extra[@]}")
    result=$(jpush "$result" '.' "$transformed")
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$result"
}

:<<'DOC'
Like jmap, but passes the element index to the callback.

Usage: jmapi callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> transformed element JSON
DOC
function jmapi() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")
  local result="[]"
  local index=0

  while IFS= read -r element; do
    local transformed
    transformed=$("$func" "$element" "$index" "${extra[@]}")
    result=$(jpush "$result" '.' "$transformed")
    ((index++))
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$result"
}

:<<'DOC'
Reduces a JSON array through a bash function, threading an accumulator.

Usage: jreduce callback_func "$json_array" initial_accumulator [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" [extra_args...] -> new accumulator JSON
DOC
function jreduce() {
  local func="$1" json_array="$2" accumulator="${3:-'{}'}"
  shift 3 2>/dev/null || shift $#
  local extra=("$@")

  while IFS= read -r element; do
    accumulator=$("$func" "$accumulator" "$element" "${extra[@]}")
  done < <(jq -c '.[]' <<< "$json_array")

  echo "$accumulator"
}

:<<'DOC'
Like jreduce, but passes the element index to the callback.

Usage: jreducei callback_func "$json_array" initial_accumulator [extra_args...]

  Callback signature:
    callback "$accumulator" "$element" "$index" [extra_args...] -> new accumulator JSON
DOC
function jreducei() {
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

Unlike jmap, this does not collect results -- use for side-effectful operations.

Usage: jforeach callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...]
DOC
function jforeach() {
  local func="$1" json_array="$2"
  shift 2
  local extra=("$@")

  while IFS= read -r element; do
    "$func" "$element" "${extra[@]}"
  done < <(jq -c '.[]' <<< "$json_array")
}

:<<'DOC'
Like jforeach, but passes the element index to the callback.

Usage: jforeachi callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...]
DOC
function jforeachi() {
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

Usage: jfind callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.
DOC
function jfind() {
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
Like jfind, but passes the element index to the callback.

Usage: jfindi callback_func "$json_array" [extra_args...]

  Callback signature:
    callback "$element" "$index" [extra_args...] -> return 0 for match, non-zero to skip

  Returns the matching element, or "null" if none matched.
DOC
function jfindi() {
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

Usage: jpluck "$json_array" '.name'
       jpluck "$json_array" '.user.id'
DOC
function jpluck() {
  local json_array="$1"
  local field
  field="$(__json_api__normalize_path "$2")"
  jq -c "[.[] | $field]" <<< "$json_array"
}

:<<'DOC'
Sums numeric values in a JSON array. Returns 0 for empty arrays.

Usage: jsum "$json_array"
       jsum "$(jpluck "$objects" '.score')"
DOC
function jsum() {
  local json_array="$1"
  local unexpected_type
  unexpected_type=$(__json_api__validate_path_type "$json_array" "." "^array$")
  if [[ -n "$unexpected_type" ]]; then
    fatal "jsum: expected array, got '$unexpected_type'"
    return 1
  fi

  jq 'add // 0' <<< "$json_array"
}

:<<'DOC'
Filters a JSON array, keeping only elements that match a jq condition.

Usage: jfilter "$json_array" '. != null'
       jfilter "$json_array" '.age > 18'
DOC
function jfilter() {
  local json_array="$1" condition="$2"
  jq -c "[.[] | select($condition)]" <<< "$json_array"
}

:<<'DOC'
Returns elements present in both JSON arrays.

Usage: j_set_intersect "$array_a" "$array_b"
DOC
function j_set_intersect() {
  local a="$1" b="$2"
  jq -c --argjson b "$b" '[.[] | select(. as $l | $b | index($l))]' <<< "$a"
}

:<<'DOC'
Returns elements in the first JSON array that are not in the second.

Usage: j_set_difference "$array_a" "$array_b"
DOC
function j_set_difference() {
  local a="$1" b="$2"
  jq -c --argjson b "$b" '[.[] | select(. as $l | $b | index($l) | not)]' <<< "$a"
}

:<<'DOC'
Concatenates two JSON arrays.

Usage: jconcat "$array_a" "$array_b"
DOC
function jconcat() {
  local a="$1" b="$2"
  jq -c --argjson b "$b" '. + $b' <<< "$a"
}

:<<'DOC'
Joins a JSON string array into a single string.

Usage: jjoin "\$json_array" ", "
       jjoin "\$json_array" " " '"\`\(.)\`"'

Optional third arg is a jq expression applied to each element before joining.
DOC
function jjoin() {
  local json_array="$1" separator="${2:-}" template="${3:-.}"
  jq -r --arg sep "$separator" "map($template) | join(\$sep)" <<< "$json_array"
}

:<<'DOC'
Splits a string on a delimiter and returns a JSON string array.
Defaults to newline if no delimiter is given.

Usage: jsplit "$lines"
       jsplit "a,b,c" ","
DOC
function jsplit() {
  local input="$1"
  local delimiter="${2-}"

  if [[ -z "$delimiter" ]]; then
    delimiter=$'\n'
  fi

  jq -c -R -s --arg d "$delimiter" '[rtrimstr("\n") | split($d) | .[] | select(length > 0)]' <<< "$input"
}

:<<'DOC'
Returns true (0) if the value is neither "null" nor empty.

Usage: jdefined "$value"
DOC
function jdefined() {
  [[ "$1" != "null" && -n "$1" ]]
}

:<<'DOC'
Returns the length of a JSON array, object (key count), or string.

Usage: jlen "$json"
DOC
function jlen() {
  jq 'length' <<< "$1"
}
