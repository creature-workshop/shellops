#!/bin/sh

: <<'FRAGMENT'
The awk backend: the structs verbs ops install needs, with no jq behind them.

api.sh picks this backend when jq is absent (or when STRUCTS_BACKEND=awk
forces it), which is what lets ops install run on a machine that has nothing
yet and install jq like any other pinned package. It covers the path and
callback verbs -- the ones whose arguments are data. A verb whose argument is
a jq expression has no meaning without jq and refuses loudly instead.

Two knowing divergences from the jq backend, both formatting: structured
values print compact where jq -r would pretty-print, and object keys keep
insertion order in serialized output (keys are still sorted by @keys).
Values re-parse identically either way.
FRAGMENT

: <<'CONST'
Every verb this backend ports, one name per word. api.sh generates each
public @<verb> from this list as a call to the live backend's
implementation -- __structs_jq__<verb> in api.sh, __structs_awk__<verb>
here, or __structs__silt__<verb> in silt/backend.sh. Porting a verb is
exactly: write the three implementations and add its name here. A name
missing from this list means no @<verb> is defined at all, which fails
loudly on first use.
CONST
__structs__PORTED_VERBS='unwrap scalar set push last first pop shift take compact sum intersect difference concat unique entries keys values join split is_valid encode_string len'

: <<'FUN'
Runs one awk op (a program file in awk/ beside the engine) under @awk, which
loads the runtime ahead of it. Arguments reach the op through SP_*
environment variables, exported by each caller -- never -v, which rewrites
backslash escapes in values.
FUN
__structs__awk() {
  __structs__awk__structs__awk__op="$1"
  shift
  @awk "$__structs__DIR/awk/$__structs__awk__structs__awk__op.awk" "$@"
}

: <<'FUN'
Passes on the jq backend; fails the named refusal on any other. Unported
verbs need no guard -- the jq shadow in api.sh catches them -- so this is
for refusing a specific argument form by name, like @join with a template.
FUN
__structs__require_jq() {
  if [ "$__structs__BACKEND" = "jq" ]; then
    return 0
  fi
  fatal "$1: needs the jq backend; install jq (ops install jq) or drop the jq-expression argument"
  return 1
}

: <<'FUN'
What jq -r prints for the value at path $2 of document $1.
FUN
__structs__awk__query_raw() {
  println "$1" \
    | SP_PATH="$2" __structs__awk get
}

: <<'FUN'
The jq type name of the value at path $2 of document $1 (null when absent).
FUN
__structs__awk__query_type() {
  println "$1" \
    | SP_PATH="$2" __structs__awk type
}

: <<'FUN'
The awk half of __structs__query_first: one awk per path until one holds a
defined value, then the default.
FUN
__structs__awk__query_first() {
  __structs__awk__query_first__json="$1"
  __structs__awk__query_first__default="$2"
  shift 2

  for __structs__awk__query_first__path in "$@"; do
    __structs__awk__query_first__value="$(__structs__awk__query_raw "$__structs__awk__query_first__json" "$__structs__awk__query_first__path")"
    if @defined "$__structs__awk__query_first__value"; then
      println "$__structs__awk__query_first__value"
      return 0
    fi
  done

  println "$__structs__awk__query_first__default"
}

: <<'FUN'
@set's backend half: applies path/value pairs to $1 and prints the document.
Pair marshaling happens in a subshell so the SP_* exports die with the call.
FUN
__structs__awk__set() {
  __structs__awk__set__json="$1"
  shift
  (
    __structs__awk__set__i=0
    while [ $# -ge 2 ]; do
      export "SP_PATH_$__structs__awk__set__i=$(__structs__normalize_path "$1")"
      export "SP_VAL_$__structs__awk__set__i=$2"
      if __structs__is_json "$2"; then
        export "SP_ISJSON_$__structs__awk__set__i=1"
      else
        export "SP_ISJSON_$__structs__awk__set__i=0"
      fi
      __structs__awk__set__i=$((__structs__awk__set__i + 1))
      shift 2
    done
    export SP_N="$__structs__awk__set__i"
    println "$__structs__awk__set__json" | __structs__awk set
  )
}

: <<'FUN'
@push's marshaling half: appends values to the array at the already
normalized path $2 of $1. Pair marshaling happens in a subshell so the SP_*
exports die with the call.
FUN
__structs__awk__push_at() {
  __structs__awk__push_at__json="$1"
  __structs__awk__push_at__path="$2"
  shift 2
  (
    __structs__awk__push_at__i=0
    for __structs__awk__push_at__value in "$@"; do
      export "SP_VAL_$__structs__awk__push_at__i=$__structs__awk__push_at__value"
      if __structs__is_json "$__structs__awk__push_at__value"; then
        export "SP_ISJSON_$__structs__awk__push_at__i=1"
      else
        export "SP_ISJSON_$__structs__awk__push_at__i=0"
      fi
      __structs__awk__push_at__i=$((__structs__awk__push_at__i + 1))
    done
    export SP_N="$__structs__awk__push_at__i"
    export SP_PATH="$__structs__awk__push_at__path"
    println "$__structs__awk__push_at__json" | __structs__awk push
  )
}

: <<'FUN'
The awk half of @push: resolves the optional path (defaulting to the root),
then hands off to __structs__awk__push_at.
FUN
__structs__awk__push() {
  if [ $# -eq 2 ]; then
    __structs__awk__push_at "$1" "." "$2"
  else
    __structs__awk__push__json="$1"
    __structs__awk__push__path="$(__structs__normalize_path "$2")"
    shift 2
    __structs__awk__push_at "$__structs__awk__push__json" "$__structs__awk__push__path" "$@"
  fi
}

: <<'FUN'
The awk half of __structs__is_json.
FUN
__structs__awk__is_json() {
  [ -n "$1" ] && println "$1" | __structs__awk is_valid >/dev/null 2>&1
}

: <<'FUN'
The awk half of __structs__each.
FUN
__structs__awk__each() {
  println "$1" | __structs__awk each || true
}

: <<'FUN'
The awk half of __structs__collect.
FUN
__structs__awk__collect() {
  println "$1" | __structs__awk collect
}

: <<'FUN'
The awk half of @let: one awk prints an assignment per key, and eval binds
them in the caller's shell. Key marshaling happens in a subshell so the
SP_* exports die with the call.
FUN
__structs__awk__let() {
  __structs__awk__let__json="$1"
  __structs__awk__let__prefix="$2"
  shift 2
  __structs__awk__let__assignments="$(
    __structs__awk__let__i=0
    for __structs__awk__let__key in "$@"; do
      export "SP_KEY_$__structs__awk__let__i=$__structs__awk__let__key"
      __structs__awk__let__i=$((__structs__awk__let__i + 1))
    done
    export SP_N="$__structs__awk__let__i"
    export SP_PREFIX="$__structs__awk__let__prefix"
    println "$__structs__awk__let__json" | __structs__awk let
  )" || return 1
  eval "$__structs__awk__let__assignments"
}

: <<'FUN'
The awk half of @unwrap. The options object goes unread: this backend
already prints structured values compact, so the "compact" toggle changes
nothing.
FUN
__structs__awk__unwrap() {
  println "$1" | __structs__awk unwrap
}

: <<'FUN'
The awk half of @scalar.
FUN
__structs__awk__scalar() {
  __structs__awk__scalar__query="$(__structs__normalize_path "${2:-.}")"
  println "$1" | SP_PATH="$__structs__awk__scalar__query" __structs__awk scalar
}

: <<'FUN'
The awk half of @last.
FUN
__structs__awk__last() {
  println "$1" | __structs__awk last
}

: <<'FUN'
The awk half of @first.
FUN
__structs__awk__first() {
  println "$1" | __structs__awk first
}

: <<'FUN'
The awk half of @pop.
FUN
__structs__awk__pop() {
  println "$1" | __structs__awk pop
}

: <<'FUN'
The awk half of @shift.
FUN
__structs__awk__shift() {
  println "$1" | __structs__awk shift
}

: <<'FUN'
The awk half of @take.
FUN
__structs__awk__take() {
  __structs__take_guard "$1" "$2" || return 1
  println "$1" | SP_END="$2" __structs__awk take
}

: <<'FUN'
The awk half of @compact.
FUN
__structs__awk__compact() {
  __structs__require_valid "@compact" "$1" || return 1
  println "$1" | __structs__awk compact
}

: <<'FUN'
The awk half of @sum.
FUN
__structs__awk__sum() {
  __structs__require_root_type "@sum" "$1" array || return 1
  println "$1" | __structs__awk sum
}

: <<'FUN'
The awk half of @intersect.
FUN
__structs__awk__intersect() {
  println "$1" | SP_B="$2" __structs__awk intersect
}

: <<'FUN'
The awk half of @difference.
FUN
__structs__awk__difference() {
  println "$1" | SP_B="$2" __structs__awk difference
}

: <<'FUN'
The awk half of @concat. Both arrays stream through stdin for the same
ARG_MAX reason the jq half slurps them.
FUN
__structs__awk__concat() {
  printf '%s\n%s\n' "$1" "$2" | __structs__awk concat
}

: <<'FUN'
The awk half of @unique.
FUN
__structs__awk__unique() {
  println "$1" | __structs__awk unique
}

: <<'FUN'
The awk half of @entries.
FUN
__structs__awk__entries() {
  __structs__require_root_type "@entries" "$1" object || return 1
  println "$1" | __structs__awk entries
}

: <<'FUN'
The awk half of @keys.
FUN
__structs__awk__keys() {
  println "$1" | __structs__awk keys
}

: <<'FUN'
The awk half of @values.
FUN
__structs__awk__values() {
  println "$1" | __structs__awk values
}

: <<'FUN'
The awk half of @join. A template argument is a jq expression, which only
the jq backend can evaluate, so one refuses by name here.
FUN
__structs__awk__join() {
  if [ "${3:-.}" != "." ]; then
    __structs__require_jq "@join with a template" || return 1
  fi
  println "$1" | SP_SEP="${2:-}" __structs__awk join
}

: <<'FUN'
The awk half of @split.
FUN
__structs__awk__split() {
  __structs__split_delimiter "${2-}"
  println "$1" | SP_D="$__structs__split_delimiter__result" __structs__awk split
}

: <<'FUN'
The awk half of @is_valid.
FUN
__structs__awk__is_valid() {
  println "$1" | __structs__awk is_valid >/dev/null 2>&1
}

: <<'FUN'
The awk half of @encode_string.
FUN
__structs__awk__encode_string() {
  SP_V="$1" __structs__awk encode_string < /dev/null
}

: <<'FUN'
The awk half of @len.
FUN
__structs__awk__len() {
  println "$1" | __structs__awk len
}
