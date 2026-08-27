#!/bin/sh
# shellcheck disable=SC2119  # bare @arr/@obj are the structs empty constructors

:<<'DOC'
Job-input fingerprinting: the module that reads an input declares it, and
declaring it is what gets it reported.

A report names the variable and whether it is unset, empty, or set. A set one
carries its length, and then what its kind allows: a secret its sha256's first
twelve hex digits and its scheme prefix, which tell a missing value from a stale
one -- compare the digest against the copy in the password manager -- without a
job log ever holding it; an input its value, there being nothing to protect and
the value saying more than any digest of it would.

The kinds part because the report does, not because the declaration does. A
wrong non-secret breaks a pipeline as quietly as a wrong token, so both are
declared the same way, which is what the DSL's env block says by typing an entry
@secret or @string (planning/docs/features/env-block.md).

One input is one declaration, named as the chain of variables its reader falls
back through in order, and for a non-secret the default it uses when none of
them supplies a value. A chain's report marks the name the value came from, so
an input arriving from a name nobody meant is visible rather than inferred.

A name is reported once per process, so a module sourced twice, and a name two
modules both read, still get one line -- carrying the marker of whichever chain
resolved to it, however late the module declaring that chain was sourced.

A declaration is a struct object and a report a struct array of lines, folded up
and returned through stdout, so nothing here accumulates in a string. A secret's
value is the one exception: it reaches sha256sum and cut down a pipe and never
becomes a jq argument, because argv is readable from outside the process and the
value is the one thing that must not be.

Environment:
  FINGERPRINT_OUT    A file every report is appended to. Setting it puts the
                     process in reporting mode: a declaration reports itself as
                     its module is sourced, so an input appears because the job
                     used the module that reads it.
  FINGERPRINT_DEFER  true holds declarations for a caller that reports them
                     itself. With neither variable set, a declaration is a
                     no-op that spends nothing.

Usage:
  import "$SHELLOPS_DIR/lib/fingerprint/api.sh"

  fingerprint_secret GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN
  fingerprint_input SHELLOPS_FORGE=gitlab
  fingerprint_report
DOC

import "$SHELLOPS_DIR/lib/structs/api.sh"

# The chains awaiting a report, and the names this process has already reported.
# Each is materialized on first use so a process that never reports pays
# nothing, and each survives a re-import, since a second module asking for this
# one re-sources it.
__fingerprint__PENDING="${__fingerprint__PENDING:-}"
__fingerprint__REPORTED="${__fingerprint__REPORTED:-}"

# How much of a value may be read for its scheme. A value carrying no scheme at
# all gives away no more than this.
__fingerprint__SCHEME_WINDOW=12

# How much of a non-secret value a line carries. Long enough for the settings
# this reports, short enough to leave the line readable.
__fingerprint__VALUE_WINDOW=32

:<<'DOC'
Declares one secret this module reads, as the chain of variable names it falls
back through in preference order. A lone name is a chain of one.

A declaration states a fact about the module holding it, so it belongs beside
that module's imports and carries no default: a literal default for a secret is
either useless or a leak, and the value comes from the environment.

Usage: fingerprint_secret FORGE_PR_TOKEN CI_JOB_TOKEN
DOC
fingerprint_secret() {
  if [ "$#" -eq 0 ]; then
    error "fingerprint_secret: a secret is at least one variable name"
    return 1
  fi

  case "$1" in
    *=*)
      error "fingerprint_secret: a secret takes no default: $1"
      return 1
      ;;
  esac

  __fingerprint__declare secret "$(@arr "$@")" ''
}

:<<'DOC'
Declares one non-secret input this module reads, as the chain of variable names
it falls back through in preference order, the first optionally carrying the
default its reader uses when nothing supplies a value. That default is bound on
the first name when no name in the chain supplies a value, so later readers
see it. Binding runs even when reporting is off: owning the variable is not a
reporting concern.

Its value is reported rather than digested: an input that may appear in a job
log says more as itself than as a hash of itself. Declaring one is therefore an
assertion that it holds nothing a log must not carry -- what the DSL says by
typing an env entry @string rather than @secret.

Usage: fingerprint_input SHELLOPS_FORGE=gitlab
DOC
fingerprint_input() {
  if [ "$#" -eq 0 ]; then
    error "fingerprint_input: an input is at least one variable name"
    return 1
  fi

  __fingerprint_input__names="$(@arr "${1%%=*}")"
  __fingerprint_input__default=''
  case "$1" in
    *=*) __fingerprint_input__default="${1#*=}" ;;
  esac

  shift
  __fingerprint_input__names="$(@concat \
    "$__fingerprint_input__names" \
    "$(@arr "$@")"
  )"

  __fingerprint__declare \
    input \
    "$__fingerprint_input__names" \
    "$__fingerprint_input__default"

  __fingerprint__bind_default \
    "$__fingerprint_input__names" \
    "$__fingerprint_input__default"
}

:<<'DOC'
Exports <default> onto the first name in <names> when no name in the chain
supplies a value.
DOC
__fingerprint__bind_default() {
  if [ -z "$2" ]; then
    return 0
  fi

  if [ -n "$(__fingerprint__winner "$1")" ]; then
    return 0
  fi

  export "$(@unwrap "$(@first "$1")")=$2"
}

:<<'DOC'
Holds one declaration of kind <kind> over the chain <names>, whose reader falls
back to <default> when no name in it supplies a value, for the report to pick
up. Each name's state and the name the chain resolved to are taken now, so a
later bind of the default cannot rewrite the line.
DOC
__fingerprint__declare() {
  __fingerprint__declare__mode="$(fingerprint_mode)"
  if [ "$__fingerprint__declare__mode" = off ]; then
    return 0
  fi

  __fingerprint__declare__pending="$(__fingerprint__pending)"
  __fingerprint__PENDING="$(@push \
    "$__fingerprint__declare__pending" \
    "$(@obj \
      '.kind' "$1" \
      '.names' "$2" \
      '.default' "$3" \
      '.winner' "$(__fingerprint__winner "$2")" \
      '.seen' "$(__fingerprint__snapshot "$1" "$2" "$3")"
    )"
  )"

  if [ "$__fingerprint__declare__mode" = live ]; then
    fingerprint_report >&2
  fi
}

:<<'DOC'
Prints the fingerprint of every secret declared and not yet reported, one line
per variable name, and appends the same lines to FINGERPRINT_OUT.

Usage: fingerprint_report
DOC
fingerprint_report() {
  __fingerprint_report__chains="$(__fingerprint__pending)"
  __fingerprint__PENDING=""

  __fingerprint_report__empty="$(__fingerprint__empty_report)"
  __fingerprint_report__marked="$(__fingerprint__marked "$__fingerprint_report__chains")"
  __fingerprint_report__report="$(@reduce __fingerprint__fold_chain \
    "$__fingerprint_report__chains" \
    "$__fingerprint_report__empty" \
    "$__fingerprint_report__marked"
  )"

  __fingerprint__REPORTED="$(@get "$__fingerprint_report__report" '.reported')"
  __fingerprint__emit "$(@get "$__fingerprint_report__report" '.lines')"
}

:<<'DOC'
Prints how a declaration is reported in this process: "deferred" when a caller
reports declarations itself, "live" when each one reports as it is made, and
"off" when nothing will read them.
DOC
fingerprint_mode() {
  if @is_true "${FINGERPRINT_DEFER:-false}"; then
    printf 'deferred\n'
    return 0
  fi

  if [ -n "${FINGERPRINT_OUT:-}" ]; then
    printf 'live\n'
    return 0
  fi

  printf 'off\n'
}

:<<'DOC'
Prints the line for the <kind> input <name>, whose reader falls back to
<default>, suffixed with <marker> when one is given.
DOC
fingerprint_line() {
  __fingerprint__compose "$2" "$(__fingerprint__state "$1" "$2" "$3")" "$4"
}

:<<'DOC'
Prints the state half of a line for the <kind> input <name>, whose reader
falls back to <default>: unset, empty, or set, taken from the environment as
it stands now.
DOC
__fingerprint__state() {
  if @is_false "$(fingerprint_var_is_set "$2")"; then
    __fingerprint__unset_state "$1" "$3"
    return 0
  fi

  __fingerprint__state__value="$(fingerprint_var_value "$2")"
  if [ -z "$__fingerprint__state__value" ]; then
    printf 'empty'
    return 0
  fi

  __fingerprint__set_state "$1" "$__fingerprint__state__value"
}

:<<'DOC'
The state of each name in <names> for a <kind> declaration whose reader falls
back to <default>, as an object keyed by name. Taken now so a later bind of
that default cannot rewrite the line.
DOC
__fingerprint__snapshot() {
  @reduce __fingerprint__fold_snapshot "$2" "$(@obj)" "$1" "$3"
}

:<<'DOC'
@reduce callback: adds the state of <name> to <seen>.

  $1 the states so far
  $2 the variable name (wrapped)
  $3 the kind its declaration gave it
  $4 the value its reader falls back to
DOC
__fingerprint__fold_snapshot() {
  __fingerprint__fold_snapshot__name="$(@unwrap "$2")"

  @set "$1" \
    ".\"$__fingerprint__fold_snapshot__name\"" \
    "$(__fingerprint__state "$3" "$__fingerprint__fold_snapshot__name" "$4")"
}

:<<'DOC'
Prints whether <name> is set, an empty value included.
DOC
fingerprint_var_is_set() {
  @succeeds __fingerprint__var_is_exported "$1"
}

__fingerprint__var_is_exported() {
  printenv "$1" > /dev/null 2>&1
}

:<<'DOC'
Prints the value of <name>, or nothing when it is unset.
DOC
fingerprint_var_value() {
  printenv "$1" || true
}

:<<'DOC'
Prints the first twelve hex digits of the sha256 of <value> -- enough to match
one copy of a secret against another, far too little to walk back.
DOC
fingerprint_digest() {
  printf '%s' "$1" | sha256sum | cut -c1-12
}

:<<'DOC'
Prints as much of the non-secret <value> as a line carries: its leading
characters, with each run of whitespace standing as one _ so that one input
stays one line and one field. The line's length field is what says whether
anything was left off.
DOC
fingerprint_value_shown() {
  printf '%s' "$1" \
    | tr -s '[:space:]' '_' \
    | cut -c"1-$__fingerprint__VALUE_WINDOW"
}

:<<'DOC'
Prints the scheme prefix of <value>: its leading run up to and including the
first delimiter, or "none" when its opening characters hold no delimiter.

A token scheme is conventionally an unsecret prefix ending in a delimiter, so
reading the delimiter off the value keeps this ignorant of which schemes exist
and how each one is spelled.
DOC
fingerprint_scheme() {
  __fingerprint_scheme__head="$(printf '%s' "$1" | cut -c"1-$__fingerprint__SCHEME_WINDOW")"
  __fingerprint_scheme__prefix="$(__fingerprint__delimited_prefix "$__fingerprint_scheme__head")"

  if [ -z "$__fingerprint_scheme__prefix" ]; then
    printf 'none\n'
    return 0
  fi

  printf '%s\n' "$__fingerprint_scheme__prefix"
}

:<<'DOC'
Prints <text> up to and including its first _ or -, or nothing when it holds
neither. The two delimiters fold to one so the shell's own prefix removal finds
whichever comes first, and the character it landed on is read back from <text>
at that offset.
DOC
__fingerprint__delimited_prefix() {
  __fingerprint__delimited_prefix__folded="$(printf '%s' "$1" | tr '-' '_')"
  __fingerprint__delimited_prefix__head="${__fingerprint__delimited_prefix__folded%%_*}"

  if [ "$__fingerprint__delimited_prefix__head" = "$__fingerprint__delimited_prefix__folded" ]; then
    return 0
  fi

  __fingerprint__delimited_prefix__at=$(( ${#__fingerprint__delimited_prefix__head} + 1 ))
  __fingerprint__delimited_prefix__delimiter="$(printf '%s' "$1" \
    | cut -c"$__fingerprint__delimited_prefix__at"
  )"

  printf '%s%s\n' \
    "$__fingerprint__delimited_prefix__head" \
    "$__fingerprint__delimited_prefix__delimiter"
}

:<<'DOC'
The declared chains, an empty list until one is declared.
DOC
__fingerprint__pending() {
  if @defined "$__fingerprint__PENDING"; then
    printf '%s\n' "$__fingerprint__PENDING"
    return 0
  fi

  @arr
}

:<<'DOC'
The names already reported, an empty set until one is.
DOC
__fingerprint__reported() {
  if @defined "$__fingerprint__REPORTED"; then
    printf '%s\n' "$__fingerprint__REPORTED"
    return 0
  fi

  @obj
}

:<<'DOC'
A report holding no lines yet, carrying the names this process has already
reported so that a second report does not repeat them.
DOC
__fingerprint__empty_report() {
  __fingerprint__empty_report__reported="$(__fingerprint__reported)"

  @obj \
    '.lines' "$(@arr)" \
    '.reported' "$__fingerprint__empty_report__reported"
}

:<<'DOC'
The names the chains of <chains> resolved to, as a set.

Resolving a marker is a fact about a chain, but a line belongs to a name, so a
name two declarations reach can only carry one. Gathering the markers before any
line is composed is what keeps that line the same whichever declaration reached
the name first: the forge baseline declares its tokens bare, ahead of every
reader that falls back through one of them, so a marker settled per chain would
be lost to the order modules happen to be sourced in.
DOC
__fingerprint__marked() {
  @reduce __fingerprint__fold_marked "$1" "$(@obj)"
}

:<<'DOC'
@reduce callback: adds the name <chain> resolved to into <marked>.

  $1 the marked names so far
  $2 the chain, a struct array of variable names
DOC
__fingerprint__fold_marked() {
  __fingerprint__fold_marked__names="$(@get "$2" '.names')"

  if @is_false "$(__fingerprint__chain_falls_back "$__fingerprint__fold_marked__names")"; then
    printf '%s\n' "$1"
    return 0
  fi

  __fingerprint__fold_marked__winner="$(@get "$2" '.winner')"
  if [ -z "$__fingerprint__fold_marked__winner" ]; then
    printf '%s\n' "$1"
    return 0
  fi

  @set "$1" ".\"$__fingerprint__fold_marked__winner\"" true
}

:<<'DOC'
@reduce callback: folds a line per name in one declaration into <report>, in the
order its reader falls back through them.

  $1 the report so far
  $2 the declaration
  $3 the names some chain resolved to
DOC
__fingerprint__fold_chain() {
  @reduce __fingerprint__fold_name "$(@get "$2" '.names')" "$1" \
    "$3" \
    "$(@get "$2" '.seen')"
}

:<<'DOC'
@reduce callback: folds the line for one name into <report>, unless the report
already carries that name.

  $1 the report so far
  $2 the variable name (wrapped)
  $3 the names some chain resolved to
  $4 the states taken when the name was declared
DOC
__fingerprint__fold_name() {
  __fingerprint__fold_name__name="$(@unwrap "$2")"
  __fingerprint__fold_name__marker="$(__fingerprint__marker \
    "$3" \
    "$__fingerprint__fold_name__name"
  )"

  if @is_true "$(__fingerprint__name_says "$1" \
    "$__fingerprint__fold_name__name" \
    "$__fingerprint__fold_name__marker"
  )"; then
    printf '%s\n' "$1"
    return 0
  fi

  __fingerprint__fold_name__line="$(__fingerprint__compose \
    "$__fingerprint__fold_name__name" \
    "$(@get "$4" ".\"$__fingerprint__fold_name__name\"")" \
    "$__fingerprint__fold_name__marker"
  )"

  __fingerprint__record \
    "$1" \
    "$__fingerprint__fold_name__name" \
    "$__fingerprint__fold_name__line" \
    "$__fingerprint__fold_name__marker"
}

:<<'DOC'
Prints <report> with <line> appended and <name> reported as saying <marker>.
DOC
__fingerprint__record() {
  __fingerprint__record__grown="$(@push "$1" '.lines' "$3")"
  __fingerprint__record__said="$(__fingerprint__said "$4")"

  @set "$__fingerprint__record__grown" \
    ".reported.\"$2\"" \
    "$__fingerprint__record__said"
}

:<<'DOC'
Prints what a line carrying <marker> says of its name, "none" standing for a
line carrying no marker. The reported names hold this rather than a bare true so
that a chain can tell whether its marker is news to a name already reported.
DOC
__fingerprint__said() {
  if [ -z "$1" ]; then
    printf 'none\n'
    return 0
  fi

  printf '%s\n' "$1"
}

:<<'DOC'
Prints whether <report> already carries a line for <name> saying what a line
marked <marker> would say.

A name reported bare by an earlier report is not settled: reporting is per
declaration when a job collects as it goes, so the chain resolving to that name
may only be declared by a module sourced later. Its marker is news then, and
earns the name a second line, since the first one is already in the job log.
DOC
__fingerprint__name_says() {
  __fingerprint__name_says__said="$(@get "$1" ".reported.\"$2\"")"

  if ! @defined "$__fingerprint__name_says__said"; then
    @false
    return 0
  fi

  if [ -z "$3" ]; then
    @true
    return 0
  fi

  @succeeds [ "$__fingerprint__name_says__said" = "$3" ]
}

:<<'DOC'
Prints whether <chain> names a variable to fall back to.
DOC
__fingerprint__chain_falls_back() {
  @succeeds [ "$(@len "$1")" -gt 1 ]
}

:<<'DOC'
Prints the name in <chain> holding the value its reader resolves to -- the first
one that is set and not empty -- or nothing when none of them is.
DOC
__fingerprint__winner() {
  __fingerprint__winner__match="$(@find __fingerprint__name_has_value "$1")"

  if ! @defined "$__fingerprint__winner__match"; then
    return 0
  fi

  @unwrap "$__fingerprint__winner__match"
}

:<<'DOC'
@find predicate: succeeds when <name> (wrapped) holds a non-empty value.
DOC
__fingerprint__name_has_value() {
  __fingerprint__name_has_value__name="$(@unwrap "$1")"

  [ -n "$(fingerprint_var_value "$__fingerprint__name_has_value__name")" ]
}

:<<'DOC'
Prints the marker <name> carries given the names <marked> holds: "used" for a
name some chain resolved to, nothing otherwise. A chain of one has nothing to
resolve, so a name no chain reaches says nothing about it.
DOC
__fingerprint__marker() {
  if @is_false "$(__fingerprint__name_marked "$1" "$2")"; then
    return 0
  fi

  printf 'used\n'
}

:<<'DOC'
Prints whether some chain resolved to <name>, given the names <marked> holds.
DOC
__fingerprint__name_marked() {
  @succeeds @defined "$(@get "$1" ".\"$2\"")"
}

:<<'DOC'
Prints the "unset" half of a line for a <kind> input whose reader falls back to
<default>. A default names the value the run went on to use, so an unset input
holding one is answered rather than merely absent.
DOC
__fingerprint__unset_state() {
  if [ "$1" != input ] || [ -z "$2" ]; then
    printf 'unset'
    return 0
  fi

  printf 'unset default=%s' "$(fingerprint_value_shown "$2")"
}

:<<'DOC'
Prints the "set" half of a line for the non-empty <value> of a <kind> input.

Every kind carries the length, which is what says the shown value is only part
of a longer one. A secret adds what can be compared without disclosing it; an
input adds the value, there being nothing to protect.
DOC
__fingerprint__set_state() {
  if [ "$1" = input ]; then
    printf 'set len=%s value=%s' "${#2}" "$(fingerprint_value_shown "$2")"
    return 0
  fi

  __fingerprint__set_state__digest="$(fingerprint_digest "$2")"
  __fingerprint__set_state__scheme="$(fingerprint_scheme "$2")"

  printf 'set len=%s sha256=%s scheme=%s' \
    "${#2}" \
    "$__fingerprint__set_state__digest" \
    "$__fingerprint__set_state__scheme"
}

:<<'DOC'
Prints the line naming <name> in state <state>, suffixed with <marker> when one
is given. A line is its fields joined by a space, and an absent marker is not a
field.
DOC
__fingerprint__compose() {
  __fingerprint__compose__fields="$(@arr "$1" "$2" "$3")"
  __fingerprint__compose__present="$(@filter "$__fingerprint__compose__fields" 'length > 0')"

  @join "$__fingerprint__compose__present" ' '
}

:<<'DOC'
Prints the lines of <lines> and appends them to FINGERPRINT_OUT. A report of
nothing says nothing and leaves the file alone.
DOC
__fingerprint__emit() {
  if [ "$(@len "$1")" -eq 0 ]; then
    return 0
  fi

  @get "$1" '.[]'
  __fingerprint__append_out "$1"
}

:<<'DOC'
Appends the lines of <lines> that FINGERPRINT_OUT does not already carry,
creating its parent directory. A step that fingerprints after another one has to
add to the record rather than replace it.
DOC
__fingerprint__append_out() {
  if [ -z "${FINGERPRINT_OUT:-}" ]; then
    return 0
  fi

  __fingerprint__append_out__dir="$(dirname "$FINGERPRINT_OUT")"
  mkdir -p "$__fingerprint__append_out__dir"
  touch "$FINGERPRINT_OUT"

  @foreach __fingerprint__append_line "$1"
}

:<<'DOC'
@foreach callback: appends <line> (wrapped) to FINGERPRINT_OUT unless it is
already there.
DOC
__fingerprint__append_line() {
  __fingerprint__append_line__line="$(@unwrap "$1")"

  if grep -qxF "$__fingerprint__append_line__line" "$FINGERPRINT_OUT"; then
    return 0
  fi

  printf '%s\n' "$__fingerprint__append_line__line" >> "$FINGERPRINT_OUT"
}
