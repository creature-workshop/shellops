#!/bin/sh

: <<'FRAGMENT'
The jq backend: the verbs run jq over JSON text, one process per verb.

api.sh imports this fragment when STRUCTS_BACKEND names jq, as it imports
awk/backend.sh and silt/backend.sh for theirs, and silt/backend.sh imports
it for the jq form of the verbs it carries. It defines
__structs__jq__<verb> for each verb that has an implementation per
backend, and the jq half of each helper api.sh runs on whichever backend
is live. jq is reached as the command it is, so no stand-in shadows it.
Beside it is the jq module library, the DEFS-ONLY files the verbs
include.
FRAGMENT

# CONST: What __structs__jq__bind last bound, for the verb's jq flags: the flag that binds it, --argjson, --arg, --slurpfile or --rawfile.
__structs__jq__BIND_FLAG=""

# CONST: What __structs__jq__bind last bound: the value itself, or the path of its spill file.
__structs__jq__BIND_PAYLOAD=""

# CONST: What __structs__jq__bind last bound: the jq expression for the value, $v0, or $v0[0] when slurped from a file.
__structs__jq__BIND_REF=""

# CONST: The directory one verb spills the values that do not fit an argument to, empty before its first value; the verb hands it to __structs__jq__unspill after jq has run.
__structs__jq__BIND_DIR=""

: <<'FUN'
The jq half of __structs__query_raw.
FUN
__structs__jq__query_raw() {
  println "$1" | jq -r "$2"
}

: <<'FUN'
The jq half of __structs__query_type.
FUN
__structs__jq__query_type() {
  println "$1" | jq -r "$2 | type"
}

: <<'FUN'
The jq half of __structs__query_first: one jq tries every path, so a miss on
the preferred path costs no second exec.
FUN
__structs__jq__query_first() {
  __structs__jq__query_first__json="$1"
  __structs__jq__query_first__default="$2"
  shift 2

  __structs__jq__query_first__paths=""
  for __structs__jq__query_first__path in "$@"; do
    __structs__jq__query_first__paths="${__structs__jq__query_first__paths:+$__structs__jq__query_first__paths, }($__structs__jq__query_first__path)?"
  done

  println "$__structs__jq__query_first__json" \
    | jq \
      -L "$__structs__JQLIB" \
      -r \
      --arg default "$__structs__jq__query_first__default" \
      "include \"array\"; [$__structs__jq__query_first__paths] | first_defined(\$default)"
}

: <<'FUN'
The jq half of __structs__is_json.
FUN
__structs__jq__is_json() {
  [ -n "$1" ] && println "$1" | jq '.' >/dev/null 2>&1
}

: <<'FUN'
The jq half of __structs__each.
FUN
__structs__jq__each() {
  println "$1" | __structs__filter each.jq -c || true
}

: <<'FUN'
The jq half of __structs__collect.
FUN
__structs__jq__collect() {
  println "$1" | __structs__filter collect.jq -Rsc
}

: <<'FUN'
The jq half of @let: one jq prints an assignment per key, and eval binds
them in the caller's shell. jq is called directly rather than through
__structs__filter because --args has to come last, after the program
file, for the keys to reach it as positional arguments.
FUN
__structs__jq__let() {
  __structs__jq__let__json="$1"
  __structs__jq__let__prefix="$2"
  shift 2

  __structs__jq__let__assignments="$(
    println "$__structs__jq__let__json" \
      | jq \
        -L "$__structs__JQLIB" \
        -r \
        --arg prefix "$__structs__jq__let__prefix" \
        -f "$__structs__DIR/let.jq" \
        --args "$@"
  )" || return 1
  eval "$__structs__jq__let__assignments"
}

: <<'FUN'
The jq backend's @unwrap.
FUN
__structs__jq__unwrap() {
  __structs__jq__unwrap__opts="${2:-}"
  if [ -z "$__structs__jq__unwrap__opts" ]; then
    __structs__jq__unwrap__opts='{}'
  fi
  println "$1" | __structs__filter unwrap.jq -r --argjson opts "$__structs__jq__unwrap__opts"
}

: <<'FUN'
The jq backend's @scalar.
FUN
__structs__jq__scalar() {
  __structs__jq__scalar__query="$(__structs__normalize_path "${2:-.}")"
  println "$1" | jq -c "$__structs__jq__scalar__query" | __structs__filter scalar.jq -r
}

: <<'FUN'
Decides how jq receives <value> as the variable <name>, for @set and @push.

A value that fits an argument rides argv, typed as __structs__is_json reads it:
--argjson for JSON, --arg for a plain string. A value that does not fit is
written to a file in the call's spill directory and read back with --slurpfile
or --rawfile, so no struct value is bounded by the argument cap.

The caller cannot take the answer on stdout without a subshell per value, and a
function cannot append to its caller's positional parameters, so the three
parts of the answer land in variables the caller reads straight after:

  __structs__jq__BIND_FLAG     --argjson | --arg | --slurpfile | --rawfile
  __structs__jq__BIND_PAYLOAD  the value itself, or the path of its spill file
  __structs__jq__BIND_REF      the jq expression for the value: $v0, or $v0[0]
                               under --slurpfile, which binds an array of the
                               file's documents

The caller empties __structs__jq__BIND_DIR before its first value and hands it
to __structs__jq__unspill after jq has run.

args:
  $1  The jq variable name, without the dollar (e.g. v0)
  $2  The value

Example:
  __structs__jq__bind v0 '{"a":1}'
    ->  flag --argjson, payload {"a":1}, ref $v0
FUN
__structs__jq__bind() {
  __structs__jq__BIND_REF="\$$1"

  if __structs__fits_argv "$2"; then
    __structs__jq__bind_argv "$2"
  else
    __structs__jq__bind_file "$1" "$2"
  fi
}

: <<'FUN'
The half of __structs__jq__bind for a value that fits an argument: the value is
its own payload, under --argjson when it parses as JSON and --arg otherwise.
FUN
__structs__jq__bind_argv() {
  __structs__jq__BIND_PAYLOAD="$1"

  if __structs__is_json "$1"; then
    __structs__jq__BIND_FLAG=--argjson
  else
    __structs__jq__BIND_FLAG=--arg
  fi
}

: <<'FUN'
The half of __structs__jq__bind for a value that does not fit an argument:
writes it byte for byte to the file <name> in the spill directory, which
becomes the payload, under --slurpfile when it parses as JSON and --rawfile
otherwise.

args:
  $1  The jq variable name, without the dollar (e.g. v0)
  $2  The value
FUN
__structs__jq__bind_file() {
  __structs__jq__BIND_DIR="$(__structs__jq__spill_dir "$__structs__jq__BIND_DIR")"
  __structs__jq__BIND_PAYLOAD="$__structs__jq__BIND_DIR/$1"
  printf '%s' "$2" > "$__structs__jq__BIND_PAYLOAD"

  if __structs__is_json "$2"; then
    __structs__jq__BIND_FLAG=--slurpfile
    __structs__jq__BIND_REF="\$$1[0]"
  else
    __structs__jq__BIND_FLAG=--rawfile
  fi
}

: <<'FUN'
Prints <dir> when it names a spill directory already, and creates one and
prints it otherwise. A spill directory holds the values of one @set or @push
call that do not fit an argument, and only its owner can read it.

args:
  $1  The spill directory so far, empty before the first oversized value
FUN
__structs__jq__spill_dir() {
  if [ -n "$1" ]; then
    println "$1"
  else
    mktemp -d
  fi
}

: <<'FUN'
Removes a spill directory once jq has read it. An empty <dir> means no value
was spilled, and nothing happens.
FUN
__structs__jq__unspill() {
  if [ -n "$1" ]; then
    rm -rf -- "$1"
  fi
}

: <<'FUN'
The jq backend's @set. The paths are validated against the document, and
the jq flags and the query are built one path/value pair at a time. The
flags accumulate in the positional parameters, since POSIX sh has no
arrays: each turn consumes one pair off the front of "$@" and appends its
--arg/--argjson triple to the back, so once every pair is consumed "$@"
holds exactly the jq flags. Every pair is applied in one jq run, so a
pair cannot depend on another. With no pairs the filter is the identity,
so a bare @set or @obj passes its input through.
FUN
__structs__jq__set() {
  __structs__jq__set__json="$1"
  shift
  __structs__jq__set__expected_type="^(null|object|array)$"

  __structs__jq__set__filter=""
  __structs__jq__set__arg_num=0
  __structs__jq__set__pairs=$(( $# / 2 ))
  __structs__jq__set__i=0
  __structs__jq__BIND_DIR=""

  while [ "$__structs__jq__set__i" -lt "$__structs__jq__set__pairs" ]; do
    __structs__jq__set__path="$(__structs__normalize_path "$1")"
    __structs__jq__set__value="$2"
    shift 2

    __structs__jq__set__parent="$(__structs__parent_path "$__structs__jq__set__path")"
    __structs__jq__set__unexpected_type="$(__structs__validate_path_type "$__structs__jq__set__json" "$__structs__jq__set__parent" "$__structs__jq__set__expected_type")"
    if [ -n "$__structs__jq__set__unexpected_type" ]; then
      __structs__jq__unspill "$__structs__jq__BIND_DIR"
      fatal "put: cannot set field on '$__structs__jq__set__unexpected_type' at '$__structs__jq__set__path'"
      return 1
    fi

    __structs__jq__bind "v${__structs__jq__set__arg_num}" "$__structs__jq__set__value"
    set -- "$@" "$__structs__jq__BIND_FLAG" "v${__structs__jq__set__arg_num}" "$__structs__jq__BIND_PAYLOAD"
    __structs__jq__set__filter="${__structs__jq__set__filter:+$__structs__jq__set__filter | }${__structs__jq__set__path} = ${__structs__jq__BIND_REF}"
    __structs__jq__set__arg_num=$((__structs__jq__set__arg_num + 1))
    __structs__jq__set__i=$((__structs__jq__set__i + 1))
  done

  if [ -z "$__structs__jq__set__filter" ]; then
    __structs__jq__set__filter='.'
  fi

  __structs__jq__set__status=0
  println "$__structs__jq__set__json" | jq "$@" "$__structs__jq__set__filter" \
    || __structs__jq__set__status=$?

  __structs__jq__unspill "$__structs__jq__BIND_DIR"
  return "$__structs__jq__set__status"
}

: <<'FUN'
The jq backend's @push. The jq flags accumulate in the positional
parameters: each turn consumes one value off the front of "$@" and
appends its --arg/--argjson triple to the back, so after every value
"$@" holds exactly the jq flags.
FUN
__structs__jq__push() {
  __structs__jq__push__json="$1"

  if [ $# -eq 2 ]; then
    __structs__jq__push__path="."
    shift 1
  else
    __structs__jq__push__path="$(__structs__normalize_path "$2")"
    shift 2
  fi

  __structs__jq__push__unexpected_type="$(__structs__validate_path_type "$__structs__jq__push__json" "$__structs__jq__push__path" "^array$")"
  if [ -n "$__structs__jq__push__unexpected_type" ]; then
    fatal "append: expected array at '${__structs__jq__push__path}', got '$__structs__jq__push__unexpected_type'"
    return 1
  fi

  __structs__jq__push__filter=""
  __structs__jq__push__i=0
  __structs__jq__push__count=$#
  __structs__jq__BIND_DIR=""

  while [ "$__structs__jq__push__i" -lt "$__structs__jq__push__count" ]; do
    __structs__jq__push__value="$1"
    shift
    __structs__jq__bind "v${__structs__jq__push__i}" "$__structs__jq__push__value"
    set -- "$@" "$__structs__jq__BIND_FLAG" "v${__structs__jq__push__i}" "$__structs__jq__BIND_PAYLOAD"
    __structs__jq__push__filter="${__structs__jq__push__filter:+$__structs__jq__push__filter | }${__structs__jq__push__path} += [${__structs__jq__BIND_REF}]"
    __structs__jq__push__i=$((__structs__jq__push__i + 1))
  done

  __structs__jq__push__status=0
  println "$__structs__jq__push__json" | jq -c "$@" "$__structs__jq__push__filter" \
    || __structs__jq__push__status=$?

  __structs__jq__unspill "$__structs__jq__BIND_DIR"
  return "$__structs__jq__push__status"
}

: <<'FUN'
The jq backend's @last.
FUN
__structs__jq__last() {
  println "$1" | __structs__filter last.jq -c
}

: <<'FUN'
The jq backend's @first.
FUN
__structs__jq__first() {
  println "$1" | __structs__filter first.jq -c
}

: <<'FUN'
The jq backend's @pop.
FUN
__structs__jq__pop() {
  println "$1" | __structs__filter last.jq -c
  println "$1" | __structs__filter init.jq -c
}

: <<'FUN'
The jq backend's @shift.
FUN
__structs__jq__shift() {
  println "$1" | __structs__filter first.jq -c
  println "$1" | __structs__filter rest.jq -c
}

: <<'FUN'
The jq backend's @take.
FUN
__structs__jq__take() {
  __structs__take_guard "$1" "$2" || return 1
  println "$1" | __structs__filter take.jq -c --argjson _end "$2"
}

: <<'FUN'
The jq half of @dump.
FUN
__structs__jq__dump() {
  __structs__jq__dump__filter="${2:-.}"
  println "$1" | jq "$__structs__jq__dump__filter"
}

: <<'FUN'
The jq backend's @compact.
FUN
__structs__jq__compact() {
  __structs__require_valid "@compact" "$1" || return 1
  println "$1" | jq -c '.'
}

: <<'FUN'
The jq half of @pluck.
FUN
__structs__jq__pluck() {
  __structs__jq__pluck__field="$(__structs__normalize_path "$2")"
  println "$1" | jq -c "[.[] | $__structs__jq__pluck__field]"
}

: <<'FUN'
The jq half of @project.
FUN
__structs__jq__project() {
  __structs__jq__project__projection="$2"

  case "$__structs__jq__project__projection" in
    '{'?*'}') : ;;
    *)
      fatal "@project: expected object constructor (e.g. {name, color}), got '$__structs__jq__project__projection'"
      return 1
      ;;
  esac

  __structs__jq__project__unexpected_type="$(__structs__validate_path_type "$1" "." "^array$")"
  if [ -n "$__structs__jq__project__unexpected_type" ]; then
    fatal "@project: expected array, got '$__structs__jq__project__unexpected_type'"
    return 1
  fi

  println "$1" | jq -c "[.[] | $__structs__jq__project__projection]"
}

: <<'FUN'
The jq backend's @sum.
FUN
__structs__jq__sum() {
  __structs__require_root_type "@sum" "$1" array || return 1
  println "$1" | __structs__filter sum.jq
}

: <<'FUN'
The jq backend's @intersect.
FUN
__structs__jq__intersect() {
  println "$1" | __structs__filter intersect.jq -c --argjson b "$2"
}

: <<'FUN'
The jq backend's @difference.
FUN
__structs__jq__difference() {
  println "$1" | __structs__filter difference.jq -c --argjson b "$2"
}

: <<'FUN'
The jq backend's @concat. Both arrays stream through stdin, slurped,
rather than one riding --argjson on argv: a large array, such as a fully
paginated comment list, can pass ARG_MAX and fail jq with "Argument list
too long".
FUN
__structs__jq__concat() {
  printf '%s\n%s\n' "$1" "$2" | __structs__filter concat.jq -cs
}

: <<'FUN'
The jq backend's @unique.
FUN
__structs__jq__unique() {
  println "$1" | __structs__filter unique.jq -c
}

: <<'FUN'
The jq half of @merge.
FUN
__structs__jq__merge() {
  __structs__jq__merge__opts="${3:-}"
  if [ -z "$__structs__jq__merge__opts" ]; then
    __structs__jq__merge__opts='{}'
  fi
  __structs__filter merge.jq -cn \
    --argjson a "$1" --argjson b "$2" --argjson opts "$__structs__jq__merge__opts" --arg depth shallow
}

: <<'FUN'
The jq half of @deepmerge.
FUN
__structs__jq__deepmerge() {
  __structs__jq__deepmerge__opts="${3:-}"
  if [ -z "$__structs__jq__deepmerge__opts" ]; then
    __structs__jq__deepmerge__opts='{}'
  fi
  __structs__filter merge.jq -cn \
    --argjson a "$1" --argjson b "$2" --argjson opts "$__structs__jq__deepmerge__opts" --arg depth deep
}

: <<'FUN'
The jq backend's @entries.
FUN
__structs__jq__entries() {
  __structs__require_root_type "@entries" "$1" object || return 1
  println "$1" | __structs__filter entries.jq -c
}

: <<'FUN'
The jq backend's @keys.
FUN
__structs__jq__keys() {
  println "$1" | __structs__filter keys.jq -c
}

: <<'FUN'
The jq half of @flatten.
FUN
__structs__jq__flatten() {
  println "$1" | __structs__filter flatten.jq -c \
    --arg child_key "$2" --arg sep "${3:-.}"
}

: <<'FUN'
The jq backend's @values.
FUN
__structs__jq__values() {
  println "$1" | __structs__filter values.jq -c
}

: <<'FUN'
The jq backend's @join.
FUN
__structs__jq__join() {
  println "$1" | jq -r --arg sep "${2:-}" "map(${3:-.}) | join(\$sep)"
}

: <<'FUN'
The jq backend's @split.
FUN
__structs__jq__split() {
  __structs__split_delimiter "${2-}"
  println "$1" | __structs__filter split.jq -c -R -s --arg d "$__structs__split_delimiter__result"
}

: <<'FUN'
The jq backend's @is_valid.
FUN
__structs__jq__is_valid() {
  println "$1" | __structs__filter is_valid.jq -e >/dev/null 2>&1
}

: <<'FUN'
The jq half of @validate.
FUN
__structs__jq__validate() {
  __structs__jq__validate__json="$1"
  __structs__jq__validate__schema_file="$2"

  if [ ! -f "$__structs__jq__validate__schema_file" ]; then
    echo "@validate: schema file not found: $__structs__jq__validate__schema_file" >&2
    return 1
  fi

  __structs__jq__validate__schema="$(cat "$__structs__jq__validate__schema_file")"

  __structs__jq__validate__schema_dir="$(dirname -- "$__structs__jq__validate__schema_file")"

  # shellcheck disable=SC2016
  case "$__structs__jq__validate__schema" in
    *'"$ref"'*)
      __structs__jq__validate__docs="$(__structs__ref_documents "$__structs__jq__validate__schema" "$__structs__jq__validate__schema_dir")"
      ;;
    *)
      __structs__jq__validate__docs='[]'
      ;;
  esac

  println "$__structs__jq__validate__json" \
    | __structs__filter jsonschema.jq \
      --argjson schema "$__structs__jq__validate__schema" \
      --argjson docs "$__structs__jq__validate__docs" >/dev/null
}

: <<'FUN'
The jq backend's @encode_string.
FUN
__structs__jq__encode_string() {
  __structs__filter encode_string.jq -n --arg v "$1"
}

: <<'FUN'
The jq backend's @len.
FUN
__structs__jq__len() {
  println "$1" | __structs__filter len.jq
}
