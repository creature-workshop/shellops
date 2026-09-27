#!/bin/sh

:<<'FRAGMENT'
Enums: a closed set of words declared once as constants. @enum binds one
constant per member, PREFIX_MEMBER, to the member's word, so the function
that answers one and the case that dispatches on it read the same name, a
plain variable with no subshell behind it; a misspelt reference is unbound
rather than unmatched. @enum_values lists the set, @enum_check holds a word
from outside to it, and @enum_rank says where a word stands in the order the
members were declared in. A declaration runs at import in every process that
loads its module, so it is shell alone and starts no subprocess: its private
helpers hand a result back in a variable named for them, never on stdout.

An enum is a type (type.sh): a declaration registers PREFIX as one, its
from role @enum_check and its values @enum_values, so
kinds__call type PREFIX is <word> asks the set the way it asks any type.
Sourced by api.sh after type.sh, which owns the kind, and the constructor
@enum_values leans on.

  @enum __releases__TIP TAGGED RECORDED UNRELEASED
  case "$(releases__tip_state "$version")" in
    "$__releases__TIP_TAGGED") ... ;;
  esac
FRAGMENT

__structs__enum__UPPER=ABCDEFGHIJKLMNOPQRSTUVWXYZ
__structs__enum__LOWER=abcdefghijklmnopqrstuvwxyz

:<<'PUB_FUN'
Declare the enum PREFIX with the members that follow, binding PREFIX_MEMBER
to each member's word in the calling shell. A member is NAME, an upper-case
identifier whose word is its lower case, or NAME=word for a word of its
own. Declaring a prefix again with the same members is harmless; with
different ones it fails.

  @enum __pool__TAG FUZZ=fuzz-runner LANDING  ->  __pool__TAG_FUZZ=fuzz-runner, __pool__TAG_LANDING=landing

Usage: @enum <PREFIX> <MEMBER>[=<word>]...
PUB_FUN
@enum() {
  __structs__enum__prefix="$1"
  shift
  if ! __structs__enum_is_identifier "$__structs__enum__prefix" || [ $# -eq 0 ]; then
    error "@enum: a prefix that is an identifier and at least one member are required"
    return 1
  fi
  __structs__enum_words "$@" || return 1
  __structs__enum_declared "$__structs__enum__prefix"
  if [ -n "$__structs__enum_declared__words" ] && [ "$__structs__enum_declared__words" != "$__structs__enum_words__words" ]; then
    error "@enum: $__structs__enum__prefix is already declared with values: $__structs__enum_declared__words"
    return 1
  fi
  __structs__enum_bind "$__structs__enum__prefix" "$@"
  eval "__structs__ENUM_VALUES__${__structs__enum__prefix}=\$__structs__enum_words__words"
  __structs__enum_declare_type "$__structs__enum__prefix"
}

:<<'FUN'
Registers the enum <prefix> as a type: defines its is, from and values
roles as the plain functions the type kind reads, <prefix>_is holding a
word to the set quietly, <prefix>_from as @enum_check and <prefix>_values
as @enum_values, then registers the name. The definitions are eval in the
calling shell, so a declaration still starts no subprocess.
FUN
__structs__enum_declare_type() {
  eval "${1}_is() { __structs__enum_is $1 \"\$1\"; }
${1}_from() { @enum_check $1 \"\$1\"; }
${1}_values() { @enum_values $1; }"
  kinds__register type "$1" "$__structs__roles__REQUIRED"
}

:<<'FUN'
Succeeds quietly when the enum <prefix> holds <word>, fails quietly
otherwise or when no enum was declared under the prefix.
FUN
__structs__enum_is() {
  __structs__enum_declared "$1"
  __structs__enum_holds "$__structs__enum_declared__words" "$2"
}

:<<'PUB_FUN'
Prints the words of the enum PREFIX as a struct array, in declaration
order. Fails naming the prefix when no enum was declared under it.

  @enum_values __releases__TIP  ->  ["tagged","recorded","unreleased"]
PUB_FUN
@enum_values() {
  __structs__enum_declared "$1"
  if [ -z "$__structs__enum_declared__words" ]; then
    error "@enum_values: no enum declared as: $1"
    return 1
  fi
  # A word never holds whitespace or a glob character, so splitting is exact.
  # shellcheck disable=SC2086
  set -- $__structs__enum_declared__words
  @arr "$@"
}

:<<'PUB_FUN'
Prints <word> once the enum PREFIX is known to hold it: the check at a
boundary, where a word arrives from a file, a flag or an API. A word
outside the set fails naming the set.

  @enum_check __releases__TIP tagged  ->  tagged

Usage: @enum_check <PREFIX> <word>
PUB_FUN
@enum_check() {
  __structs__enum_declared "$1"
  if [ -z "$__structs__enum_declared__words" ]; then
    error "@enum_check: no enum declared as: $1"
    return 1
  fi
  if ! __structs__enum_holds "$__structs__enum_declared__words" "$2"; then
    error "@enum_check: not a value of $1: $2 (values: $__structs__enum_declared__words)"
    return 1
  fi
  printf '%s\n' "$2"
}

:<<'PUB_FUN'
Prints the rank of <word> in the enum PREFIX: its place in the order the
members were declared in, the first member ranking 0. An enum whose order
means something, a ladder of tiers or of severities, is compared by rank. A
word is matched whole, so a spelled word with digits or punctuation ranks
like any other, and a word outside the set fails naming the set.

  @enum_rank versions__TIER beta  ->  2

Usage: @enum_rank <PREFIX> <word>
PUB_FUN
@enum_rank() {
  __structs__enum_declared "$1"
  if [ -z "$__structs__enum_declared__words" ]; then
    error "@enum_rank: no enum declared as: $1"
    return 1
  fi
  __structs__enum_rank__rank=0
  for __structs__enum_rank__word in $__structs__enum_declared__words; do
    if [ "$__structs__enum_rank__word" = "$2" ]; then
      printf '%s\n' "$__structs__enum_rank__rank"
      return 0
    fi
    __structs__enum_rank__rank=$((__structs__enum_rank__rank + 1))
  done
  error "@enum_rank: not a value of $1: $2 (values: $__structs__enum_declared__words)"
  return 1
}

:<<'FUN'
Sets __structs__enum_declared__words to the words of the enum <prefix>,
space-joined in declaration order, or to nothing when no enum was declared
under it.
FUN
__structs__enum_declared() {
  __structs__enum_declared__words=""
  if __structs__enum_is_identifier "$1"; then
    eval "__structs__enum_declared__words=\"\${__structs__ENUM_VALUES__$1:-}\""
  fi
}

:<<'FUN'
Sets __structs__enum_words__words to the words of the members "$@",
space-joined in order, failing on the first member that is not well formed.
FUN
__structs__enum_words() {
  __structs__enum_words__words=""
  for __structs__enum_words__member in "$@"; do
    __structs__enum_member "$__structs__enum_words__member" || return 1
    __structs__enum_words__words="$__structs__enum_words__words${__structs__enum_words__words:+ }$__structs__enum_member__word"
  done
}

:<<'FUN'
Binds <prefix>_NAME to the word of each member that follows, in the calling
shell. The members are already known to be well formed.
FUN
__structs__enum_bind() {
  __structs__enum_bind__prefix="$1"
  shift
  for __structs__enum_bind__member in "$@"; do
    __structs__enum_member "$__structs__enum_bind__member"
    eval "${__structs__enum_bind__prefix}_${__structs__enum_member__name}=\$__structs__enum_member__word"
  done
}

:<<'FUN'
Sets __structs__enum_member__name and __structs__enum_member__word from the
member <spelling>, NAME or NAME=word, the word being the lower-cased name
when none is spelled. Fails naming the member when either part is not well
formed.
FUN
__structs__enum_member() {
  __structs__enum_member__name="${1%%=*}"
  __structs__enum_member__word="${1#*=}"
  if [ "$__structs__enum_member__word" = "$1" ]; then
    __structs__enum_lower "$__structs__enum_member__name"
    __structs__enum_member__word="$__structs__enum_lower__word"
  fi
  __structs__enum_require_name "$__structs__enum_member__name" || return 1
  __structs__enum_require_word "$__structs__enum_member__name" "$__structs__enum_member__word"
}

:<<'FUN'
Succeeds quietly when <name> is an upper-case identifier, the shape of a
member name; fails naming it otherwise.
FUN
__structs__enum_require_name() {
  case "$1" in
    ""|[!A-Z]*|*[!A-Z0-9_]*)
      error "@enum: not a member name: $1 (an upper-case identifier)"
      return 1
      ;;
  esac
  return 0
}

:<<'FUN'
Succeeds quietly when <word> is one word, letters, digits and _ - . : / + =,
the shape of a member's word; fails naming the member <name> otherwise.
FUN
__structs__enum_require_word() {
  case "$2" in
    ""|*[!A-Za-z0-9_.:/+=-]*)
      error "@enum: not a member value for $1: '$2' (one word)"
      return 1
      ;;
  esac
  return 0
}

:<<'FUN'
Succeeds quietly when the space-joined <words> hold <word>.
FUN
__structs__enum_holds() {
  for __structs__enum_holds__word in $1; do
    if [ "$__structs__enum_holds__word" = "$2" ]; then
      return 0
    fi
  done
  return 1
}

:<<'FUN'
Sets __structs__enum_lower__word to <name> in lower case, one character at a
time, so a default word costs no subprocess.

  __structs__enum_lower FUZZ_RUNNER  ->  fuzz_runner
FUN
__structs__enum_lower() {
  __structs__enum_lower__rest="$1"
  __structs__enum_lower__word=""
  while [ -n "$__structs__enum_lower__rest" ]; do
    __structs__enum_lower_char "${__structs__enum_lower__rest%"${__structs__enum_lower__rest#?}"}"
    __structs__enum_lower__word="$__structs__enum_lower__word$__structs__enum_lower_char__char"
    __structs__enum_lower__rest="${__structs__enum_lower__rest#?}"
  done
}

:<<'FUN'
Sets __structs__enum_lower_char__char to the lower case of the one character
<char>: the letter at the same offset in the lower alphabet as <char> holds in
the upper, or <char> itself when it is not an upper-case letter.
FUN
__structs__enum_lower_char() {
  __structs__enum_lower_char__char="$1"
  __structs__enum_lower_char__before="${__structs__enum__UPPER%%"$1"*}"
  if [ "$__structs__enum_lower_char__before" = "$__structs__enum__UPPER" ]; then
    return 0
  fi
  __structs__enum_lower_char__lower="$__structs__enum__LOWER"
  while [ -n "$__structs__enum_lower_char__before" ]; do
    __structs__enum_lower_char__before="${__structs__enum_lower_char__before#?}"
    __structs__enum_lower_char__lower="${__structs__enum_lower_char__lower#?}"
  done
  __structs__enum_lower_char__char="${__structs__enum_lower_char__lower%"${__structs__enum_lower_char__lower#?}"}"
}

:<<'FUN'
Succeeds quietly when <name> is a shell identifier.
FUN
__structs__enum_is_identifier() {
  case "$1" in
    ""|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
  esac
  return 0
}
