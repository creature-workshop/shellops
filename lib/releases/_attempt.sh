#!/bin/sh
import \
  "$SHELLOPS_DIR/lib/bump/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/git/remotes.sh" \
  "$SHELLOPS_DIR/lib/git/tags.sh" \
  "$SHELLOPS_DIR/lib/releases/_certified.sh" \
  "$SHELLOPS_DIR/lib/releases/candidate.sh" \
  "$SHELLOPS_DIR/lib/releases/record/api.sh" \
  "$SHELLOPS_DIR/lib/releases/record/commit.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
An attempt: one certification of one fixed candidate (ADR.2@global,
ADR.4@global, ADR.44@shellops). It runs the tiers above dev, in order, up
to the tier auto-promote-until names. For each tier it proves the
candidate at the tier's sites (lib/releases/candidate.sh) and, on green,
earns the tier with a record off the candidate, published with its tag
(lib/releases/record/commit.sh). What lands on the trunk during the attempt does
not change it: the candidate is fixed when the attempt starts.

The attempt is stateless. A tier is earned exactly when origin holds a tag
of that tier on a record of the candidate, so a run reads the tags and
resumes at the first tier without one, and a run killed at beta picks up at
beta. The tag is the fence between two runs: a publish origin refuses means
another run took the name, and the attempt goes on only when that run
earned the tier on this candidate.

The top tier's push carries certified too (lib/releases/_certified.sh), so
the attempt's last record is what every site should show, in the same push
that earns it.

A red tier stops the attempt. The tiers before it stand, the trunk keeps
the candidate, and the outcome says where it stopped; what follows a red
attempt is OPS-1104's decision, and until then a person reverts.

  releases__attempt__run 9a02...
    ->  {"candidate": "9a02...", "version": "0.67.0",
         "earned": ["0.67.0-1.alpha", "0.67.0-1.beta", "0.67.0-1.rc"], "stopped": null}
MODULE

# CONST: The remote an attempt reads its tags from and publishes its records to.
__releases__attempt__REMOTE="origin"

: <<'PUB_FUN'
Runs an attempt against <candidate>: every tier the repository certifies on
its own, in order, each skipped when origin already holds its record and
otherwise proved and earned. Prints the outcome, {candidate, version,
earned, stopped}: the names earned, in order, and the tier the attempt
stopped at, null when it ran through. Fails, with the outcome printed, when
a tier is red or another attempt earned the name on a different candidate;
fails before any tier when the candidate resolves to no commit or carries
no version.

  releases__attempt__run 9a02...
    ->  {"candidate": "9a02...", "version": "0.67.0", "earned": [...], "stopped": null}

Usage: releases__attempt__run <candidate>
PUB_FUN
releases__attempt__run() {
  __releases__attempt__run__candidate="$(git__commit_of "$1")" || return 1
  __releases__attempt__run__version="$(releases__attempt__version "$__releases__attempt__run__candidate")" || return 1
  __releases__attempt__run__tiers="$(releases__attempt__tiers)" || return 1

  __releases__attempt__announce \
    "$__releases__attempt__run__candidate" \
    "$__releases__attempt__run__version" \
    "$__releases__attempt__run__tiers"

  __releases__attempt__run__start="$(__releases__attempt__outcome \
    "$__releases__attempt__run__candidate" \
    "$__releases__attempt__run__version"
  )"
  @get __releases__attempt__run__top "$__releases__attempt__run__tiers" '.[-1]'
  @reduce __releases__attempt__run__outcome \
    __releases__attempt__earn \
    "$__releases__attempt__run__tiers" \
    "$__releases__attempt__run__start" \
    "$__releases__attempt__run__top"

  println "$__releases__attempt__run__outcome"
  __releases__attempt__ran_through "$__releases__attempt__run__outcome"
}

: <<'FUN'
Logs the attempt that starts: on <candidate>, at <version>, over <tiers>.
FUN
__releases__attempt__announce() {
  @join __releases__attempt__announce__tiers "$3" ' '
  log "Attempt on ${1}: ${2}, tiers ${__releases__attempt__announce__tiers}."
}

: <<'FUN'
Prints the outcome an attempt on <candidate> at <version> starts from:
nothing earned, not stopped.
FUN
__releases__attempt__outcome() {
  @arr __releases__attempt__outcome__arr_1
  @null __releases__attempt__outcome__null_2
  @obj __releases__attempt__outcome__out \
    '.candidate' "$1" \
    '.version' "$2" \
    '.earned' "$__releases__attempt__outcome__arr_1" \
    '.stopped' "$__releases__attempt__outcome__null_2"
  println "$__releases__attempt__outcome__out"
}

: <<'FUN'
@reduce callback: the <outcome> with the wrapped <tier> earned, its name
appended to the earned; or stopped at the tier when earning it fails; or as
it was when the attempt stopped at an earlier tier. <top> is the attempt's
last tier, whose record carries certified.
  $1 outcome   $2 tier   $3 top
FUN
__releases__attempt__earn() {
  @unwrap __releases__attempt__earn__tier "$2"
  if ! @is_true "$(__releases__attempt__running "$1")"; then
    println "$1"
    return 0
  fi
  if @succeeds __releases__attempt__earn__succeeds_5 [ "$__releases__attempt__earn__tier" = "$3" ]; @get __releases__attempt__earn__get_4 "$1" '.version'; @get __releases__attempt__earn__get_3 "$1" '.candidate'; __releases__attempt__earn__name="$(releases__attempt__tier \
    "$__releases__attempt__earn__get_3" \
    "$__releases__attempt__earn__get_4" \
    "$__releases__attempt__earn__tier" \
    "$__releases__attempt__earn__succeeds_5"
  )"; then
    @get __releases__attempt__earn__get_6 "$1" '.earned'
    @push __releases__attempt__earn__push_7 "$__releases__attempt__earn__get_6" "$__releases__attempt__earn__name"
    @set __releases__attempt__earn__out "$1" '.earned' "$__releases__attempt__earn__push_7"
    println "$__releases__attempt__earn__out"
    return 0
  fi
  @set __releases__attempt__earn__out "$1" '.stopped' "$__releases__attempt__earn__tier"
  println "$__releases__attempt__earn__out"
}

: <<'FUN'
Prints true while the <outcome> has not stopped, false once it has.
FUN
__releases__attempt__running() {
  @get __releases__attempt__running__get_8 "$1" '.stopped'
  @null __releases__attempt__running__null_9
  @succeeds __releases__attempt__running__out [ "$__releases__attempt__running__get_8" = "$__releases__attempt__running__null_9" ]
  println "$__releases__attempt__running__out"
}

: <<'FUN'
Succeeds when the <outcome> ran through every tier, and fails when it
stopped at one: the attempt's exit status.
FUN
__releases__attempt__ran_through() {
  @is_true "$(__releases__attempt__running "$1")"
}

: <<'PUB_FUN'
Prints the version the candidate <candidate> is on: the version of the
name its lock records as latest, which on the trunk is the version and dev
alone (ADR.44@shellops). Fails when the candidate holds no lock or the lock
names no version.

  releases__attempt__version 9a02...  ->  0.67.0   (lock: 0.67.0-dev)

Usage: releases__attempt__version <candidate>
PUB_FUN
releases__attempt__version() {
  __releases__attempt__version__lock="$(git__file_at "$1" .ops/lock)" || {
    error "attempt: ${1} holds no lock, so it is on no version."
    return 1
  }
  @get __releases__attempt__version__latest "$__releases__attempt__version__lock" '.release.latest' ''
  if ! @defined "$__releases__attempt__version__latest"; then
    error "attempt: the lock at ${1} records no latest version."
    return 1
  fi
  versions__version_of "$__releases__attempt__version__latest"
}

: <<'PUB_FUN'
Prints the tiers an attempt earns, a struct array in certification order:
every tier above dev that auto-promote-until lets the pipeline earn on its
own (ADR 000033). Stable is never among them; a person grants it.

  <auto-promote-until: rc>    releases__attempt__tiers  ->  ["alpha", "beta", "rc"]
  <auto-promote-until: beta>  releases__attempt__tiers  ->  ["alpha", "beta"]

Usage: releases__attempt__tiers
PUB_FUN
releases__attempt__tiers() {
  # shellcheck disable=SC2046  # the tier words split into one element each
  @arr __releases__attempt__tiers__arr_10 $(versions__tier_words)
  @arr __releases__attempt__tiers__arr_11
  @reduce __releases__attempt__tiers__out __releases__attempt__keep_automatic "$__releases__attempt__tiers__arr_10" "$__releases__attempt__tiers__arr_11"
  # shellcheck disable=SC2046 # the tier words split into the array's elements on purpose
  println "$__releases__attempt__tiers__out"
}

: <<'FUN'
@reduce callback: <acc> with the wrapped <tier> appended when the pipeline
earns it on its own, and as it was for dev or a tier a person grants.
  $1 acc   $2 tier
FUN
__releases__attempt__keep_automatic() {
  @unwrap __releases__attempt__keep_automatic__tier "$2"
  if [ "$(versions__tier_rank "$__releases__attempt__keep_automatic__tier")" -eq 0 ]; then
    println "$1"
    return 0
  fi
  if @is_true "$(bump__rung_is_automatic "$__releases__attempt__keep_automatic__tier")"; then
    @push __releases__attempt__keep_automatic__out "$1" "$__releases__attempt__keep_automatic__tier"
    println "$__releases__attempt__keep_automatic__out"
    return 0
  fi
  println "$1"
}

: <<'PUB_FUN'
Earns <tier> for the candidate <candidate> on <version>, and prints the
name of the record that carries it. A tier origin already holds a record
of the candidate for is earned already, and its name is printed with
nothing run. Otherwise the candidate is proved at the tier's sites under
the next name the format gives, the record written and published with its
tag, and with certified when <top> is true, the tier being the attempt's
last. Fails when the proof is red, when the record cannot be written or
fails the stamp check, or when the publish is refused and the name went to
a record of another candidate.

  releases__attempt__tier 9a02... 0.67.0 rc true  ->  0.67.0-1.rc

Usage: releases__attempt__tier <candidate> <version> <tier> <top>
PUB_FUN
releases__attempt__tier() {
  __releases__attempt__tier__candidate="$1"
  __releases__attempt__tier__version="$2"
  __releases__attempt__tier__tier="$3"
  __releases__attempt__tier__top="$4"

  git__remotes__fetch_tags "$__releases__attempt__REMOTE" || return 1

  __releases__attempt__tier__earned="$(releases__attempt__earned \
    "$__releases__attempt__tier__candidate" \
    "$__releases__attempt__tier__tier"
  )" || return 1
  if @defined "$__releases__attempt__tier__earned"; then
    __releases__attempt__already "$__releases__attempt__tier__tier" "$__releases__attempt__tier__earned"
    return 0
  fi

  __releases__attempt__tier__name="$(versions__format__tag_name \
    "$__releases__attempt__tier__version" \
    "$__releases__attempt__tier__tier"
  )" || return 1
  __releases__attempt__prove \
    "$__releases__attempt__tier__candidate" \
    "$__releases__attempt__tier__tier" \
    "$__releases__attempt__tier__name" \
    || return 1

  __releases__attempt__land \
    "$__releases__attempt__tier__candidate" \
    "$__releases__attempt__tier__tier" \
    "$__releases__attempt__tier__name" \
    "$__releases__attempt__tier__top"
}

: <<'FUN'
Prints the <name> of the record that already earns <tier>, and logs that
nothing ran for it.
FUN
__releases__attempt__already() {
  log "Attempt: ${1} is earned already, by ${2}."
  println "$2"
}

: <<'FUN'
Proves <candidate> at <tier>'s sites as <name>. Fails, with the reason
logged, when the proof is red.
FUN
__releases__attempt__prove() {
  releases__release_candidate "$1" "$3" || {
    error "attempt: ${2} is red; ${1} is not proven as ${3}, and the attempt stops here."
    return 1
  }
}

: <<'FUN'
Writes the record of <candidate> named <name> and publishes it with its tag,
which earns <tier>, and with certified's advance when <top> is true, the
tier being the attempt's last: prints the name when origin takes the push,
and settles the loss when origin refuses it. Fails when the record cannot
be written or fails the stamp check, or when the push cannot be made.
FUN
__releases__attempt__land() {
  __releases__attempt__land__record="$(releases__record__write "$1" "$3")" || return 1
  __releases__attempt__land__writes="$(__releases__attempt__writes "$__releases__attempt__land__record" "$4")" || return 1
  __releases__attempt__land__landed="$(releases__record__publish \
    "$__releases__attempt__REMOTE" \
    "$__releases__attempt__land__record" \
    "$__releases__attempt__land__writes"
  )" || return 1
  if @is_true "$__releases__attempt__land__landed"; then
    log "Attempt: ${2} earned by ${3}."
    println "$3"
    return 0
  fi
  __releases__attempt__lost "$1" "$2" "$3"
}

: <<'FUN'
Prints the writes that land with the <record>'s tag: certified's advance
when <top> is true, nothing otherwise. Fails when the record fails the
stamp check.
FUN
__releases__attempt__writes() {
  if @is_true "$2"; then
    __releases__attempt__writes__certified="$(releases__certified__write "$1")" || return 1
    @arr __releases__attempt__writes__out "$__releases__attempt__writes__certified"
    println "$__releases__attempt__writes__out"
    return 0
  fi
  @arr __releases__attempt__writes__out
  println "$__releases__attempt__writes__out"
}

: <<'FUN'
Settles a publish of <name> that origin refused, for <candidate> on <tier>:
the local tag is dropped, origin's tags read again, and the tier counts as
earned when the name went to a record of this candidate after all, printing
that name; otherwise another attempt earned it on another candidate, and
this one fails saying so.
FUN
__releases__attempt__lost() {
  git__tag_delete "$3"
  git__remotes__fetch_tags "$__releases__attempt__REMOTE" || return 1
  __releases__attempt__lost__earned="$(releases__attempt__earned "$1" "$2")" || return 1
  if @defined "$__releases__attempt__lost__earned"; then
    log "Attempt: ${2} was earned by another run of this attempt, ${__releases__attempt__lost__earned}."
    println "$__releases__attempt__lost__earned"
    return 0
  fi
  error "attempt: origin refused ${3}; another attempt earned the name on a different candidate, so this one stops at ${2}."
  return 1
}

: <<'PUB_FUN'
Prints the name of the record of <candidate> that carries <tier>: the tag
this clone holds whose commit's parent is the candidate, whose message
carries the record trailer, and whose name sits on the tier. Prints
nothing when no tag does. Read after a fetch of origin's tags, this is the
tier's state on the forge.

  releases__attempt__earned 9a02... rc  ->  0.67.0-1.rc
  releases__attempt__earned 9a02... rc  ->  (nothing)

Usage: releases__attempt__earned <candidate> <tier>
PUB_FUN
releases__attempt__earned() {
  __releases__attempt__earned__tags="$(git__tags)" || return 1
  @arr __releases__attempt__earned__arr_12
  @reduce __releases__attempt__earned__records __releases__attempt__pick_record "$__releases__attempt__earned__tags" "$__releases__attempt__earned__arr_12" "$1" "$2"
  if @empty "$__releases__attempt__earned__records"; then
    printf '\n'
    return 0
  fi
  @get __releases__attempt__earned__out "$__releases__attempt__earned__records" '.[0]'
  println "$__releases__attempt__earned__out"
}

: <<'FUN'
@reduce callback: <acc> with the wrapped tag <tag> appended when it names a
record of <candidate> on <tier>, and as it was otherwise.
  $1 acc   $2 tag   $3 candidate   $4 tier
FUN
__releases__attempt__pick_record() {
  @unwrap __releases__attempt__pick_record__tag "$2"
  if @is_true "$(__releases__attempt__is_record_of "$__releases__attempt__pick_record__tag" "$3" "$4")"; then
    @push __releases__attempt__pick_record__out "$1" "$__releases__attempt__pick_record__tag"
    println "$__releases__attempt__pick_record__out"
    return 0
  fi
  println "$1"
}

: <<'FUN'
Prints true when the tag <tag> names a record of <candidate> on <tier>:
its name parses to the tier, the commit it points at carries the record
trailer, and that commit's parent is the candidate. False otherwise, a tag
that names no version included.
FUN
__releases__attempt__is_record_of() {
  __releases__attempt__is_record_of__parsed="$(versions__parse_version "$1" 2>/dev/null)" || {
    @false __releases__attempt__is_record_of__out
    println "$__releases__attempt__is_record_of__out"
    return 0
  }
  if @get __releases__attempt__is_record_of__get_13 "$__releases__attempt__is_record_of__parsed" '.pre_type' ''; [ "$__releases__attempt__is_record_of__get_13" != "$3" ]; then
    @false __releases__attempt__is_record_of__out
    println "$__releases__attempt__is_record_of__out"
    return 0
  fi
  if [ "$(releases__record__at "$1" 2>/dev/null)" != "$1" ]; then
    @false __releases__attempt__is_record_of__out
    println "$__releases__attempt__is_record_of__out"
    return 0
  fi
  if [ "$(git__commits__parent_of "$1" 2>/dev/null)" != "$2" ]; then
    @false __releases__attempt__is_record_of__out
    println "$__releases__attempt__is_record_of__out"
    return 0
  fi
  @true __releases__attempt__is_record_of__out
  println "$__releases__attempt__is_record_of__out"
}
