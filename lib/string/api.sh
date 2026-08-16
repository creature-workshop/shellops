#!/bin/sh
# General-purpose string utilities for shellops.

import "$SHELLOPS_DIR/lib/structs/api.sh"

# ── Predicates ────────────────────────────────────────────────────────

:<<'DOC'
Returns 0 if text contains the given substring, 1 otherwise.

Usage: string_contains "$text" "$substring"
DOC
string_contains() {
  case "$1" in
    *"$2"*) return 0 ;;
    *) return 1 ;;
  esac
}

:<<'DOC'
Returns 0 if text starts with the given prefix, 1 otherwise.

Usage: string_starts_with "$text" "$prefix"
DOC
string_starts_with() {
  case "$1" in
    "$2"*) return 0 ;;
    *) return 1 ;;
  esac
}

:<<'DOC'
Returns 0 if text ends with the given suffix, 1 otherwise.

Usage: string_ends_with "$text" "$suffix"
DOC
string_ends_with() {
  case "$1" in
    *"$2") return 0 ;;
    *) return 1 ;;
  esac
}

:<<'DOC'
Prints TEXT with trailing newlines removed.

Usage: string_trim_newlines "$text"
DOC
string_trim_newlines() {
  __string_trim_newlines__text="$1"
  __string_trim_newlines__nl="$(printf '\n')"
  while [ -n "$__string_trim_newlines__text" ] \
    && [ "${__string_trim_newlines__text%"$__string_trim_newlines__nl"}" != "$__string_trim_newlines__text" ]
  do
    __string_trim_newlines__text="${__string_trim_newlines__text%"$__string_trim_newlines__nl"}"
  done
  printf '%s' "$__string_trim_newlines__text"
}

# ── Substitution ──────────────────────────────────────────────────────

:<<'DOC'
Replaces every literal occurrence of a marker in text with a replacement,
preserving empty segments (leading, trailing, and adjacent matches round-trip
exactly, e.g. ",a," with marker "," -> "-a-"). Pure POSIX parameter expansion,
so it sidesteps @split/@join (whose backend drops empty segments). Internal
helper; callers should go through string_replace / string_replace_json.

Usage: __string__replace_all "$text" "$marker" "$replacement"
DOC
__string__replace_all() {
  __string__replace_all__rest="$1"
  __string__replace_all__marker="$2"
  __string__replace_all__replacement="$3"
  __string__replace_all__out=""

  while :; do
    case "$__string__replace_all__rest" in
      *"$__string__replace_all__marker"*)
        __string__replace_all__out="$__string__replace_all__out${__string__replace_all__rest%%"$__string__replace_all__marker"*}$__string__replace_all__replacement"
        __string__replace_all__rest="${__string__replace_all__rest#*"$__string__replace_all__marker"}"
        ;;
      *)
        printf '%s\n' "$__string__replace_all__out$__string__replace_all__rest"
        return 0
        ;;
    esac
  done
}

:<<'DOC'
Replaces every occurrence of a literal marker with a plain string.
Markers are exact substrings, not patterns.

Usage: string_replace "$text" "$marker" "$replacement"
DOC
string_replace() {
  __string_replace__text="$1"
  __string_replace__marker="$2"
  __string_replace__replacement="$3"
  string_replace_json "$__string_replace__text" "$__string_replace__marker" "$(@encode_string "$__string_replace__replacement")"
}

:<<'DOC'
Replaces every occurrence of a literal marker with a JSON value. JSON strings
are inserted as raw text; structured values (objects, arrays, numbers, booleans,
null) are serialized to compact JSON first.

Usage: string_replace_json "$text" "$marker" "$value_json"
DOC
string_replace_json() {
  __string_replace_json__text="$1"
  __string_replace_json__marker="$2"
  __string_replace_json__value_json="$3"

  if [ -z "$__string_replace_json__marker" ]; then
    fatal "string_replace_json: marker must be non-empty"
    return 1
  fi

  if ! @is_valid "$__string_replace_json__value_json"; then
    fatal "string_replace_json: value must be valid JSON"
    return 1
  fi

  __string_replace_json__rendered="$(@unwrap "$__string_replace_json__value_json" "$(@obj '.compact' true)")"
  __string__replace_all "$__string_replace_json__text" "$__string_replace_json__marker" "$__string_replace_json__rendered"
}

:<<'DOC'
Reads a file and applies one marker substitution (same rules as
string_replace_json). Writes the result to stdout.

Usage: string_replace_file "$path" "$marker" "$value_json"
DOC
string_replace_file() {
  __string_replace_file__path="$1"
  __string_replace_file__marker="$2"
  __string_replace_file__value_json="$3"

  if [ ! -f "$__string_replace_file__path" ]; then
    fatal "string_replace_file: file not found: $__string_replace_file__path"
    return 1
  fi

  string_replace_json "$(cat "$__string_replace_file__path")" "$__string_replace_file__marker" "$__string_replace_file__value_json"
}
