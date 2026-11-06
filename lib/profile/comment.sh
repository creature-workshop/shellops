#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/forge/managed_comment.sh" \
  "$SHELLOPS_DIR/lib/profile/columns.sh" \
  "$SHELLOPS_DIR/lib/profile/_measure.sh" \
  "$SHELLOPS_DIR/lib/tui/api.sh"

: <<'MODULE'
The profile report as a reader sees it: tables on the terminal, and the
managed comment on the review, rewritten on every pipeline and found again
by its marker.
MODULE

# CONST: The marker of the plain report's managed comment; a variant's adds the assignment.
__profile__comment__MARKER="<!-- shellops:profile-report -->"

: <<'PUB_FUN'
Prints the report as tables, one per profiler: a row per command and
measure with the base, the head and the difference. <base> may be empty, in
which case only the head column is filled.

  $1  Base measurements (may be empty)   $2  Head measurements
PUB_FUN
profile__print_tables() {
  @foreach __profile__comment__tui_table "$(@keys "$2")" "$1" "$2"
}

: <<'PUB_FUN'
The managed comment's body: one markdown table per profiler, a row per
command and measure with the base, the head and the difference, then the
gate's verdict and where the numbers came from.

  $1  Base measurements   $2  Head measurements   $3  The base sha
  $4  The breaches, as profile__breaches prints them
PUB_FUN
profile__comment__body() {
  __profile__comment__body__head_sha="$(git rev-parse HEAD 2>/dev/null | cut -c1-7 || true)"

  @foreach __profile__comment__markdown_table "$(@keys "$2")" "$1" "$2"
  __profile__comment__verdict "$4"
  printf '\n'
  __profile__comment__source "$3" "${__profile__comment__body__head_sha:-HEAD}"
}

: <<'PUB_FUN'
Rewrites the review's managed profile comment from the measurements. A
pipeline without a review or a token skips quietly, so local runs still
print.

  $1  Base measurements   $2  Head measurements   $3  The base sha
  $4  The breaches, as profile__breaches prints them
PUB_FUN
profile__sync_comment() {
  __profile__sync_comment__review="${FORGE_REVIEW_IID:-${CI_MERGE_REQUEST_IID:-}}"
  if ! @defined "$__profile__sync_comment__review"; then
    log "No code review context; skipping the profile comment."
    return 0
  fi

  __profile__sync_comment__token="${FORGE_PR_TOKEN:-${FORGE_ADMIN_TOKEN:-}}"
  if ! @defined "$__profile__sync_comment__token"; then
    log "No forge token; skipping the profile comment."
    return 0
  fi

  __profile__sync_comment__options="$(@obj \
    '.review_number' "$__profile__sync_comment__review" \
    '.token' "$__profile__sync_comment__token"
  )"
  __profile__sync_comment__comments="$(
    forge__list_review_comments "$__profile__sync_comment__options"
  )" || return 1

  forge__sync_managed_comment \
    "$__profile__sync_comment__options" \
    "$__profile__sync_comment__comments" \
    "$(profile__marker)" \
    "$(profile__comment__body "$1" "$2" "$3" "$4")" \
    > /dev/null

  log "Profile comment is current on review $__profile__sync_comment__review."
}

: <<'PUB_FUN'
The marker of the review's managed profile comment: the plain report's,
or one that names the variant, so a variant's report is a comment of its
own beside the plain report's.

  profile__marker  ->  <!-- shellops:profile-report -->
  PROFILE_VARIANT=STRUCTS_BACKEND=silt profile__marker  ->  <!-- shellops:profile-report:STRUCTS_BACKEND=silt -->
PUB_FUN
profile__marker() {
  if @defined "$(profile__variant)"; then
    println "<!-- shellops:profile-report:$(profile__variant) -->"
  else
    println "$__profile__comment__MARKER"
  fi
}

: <<'FUN'
@foreach callback: the table of the wrapped <profiler>.

  $1  The profiler, wrapped   $2  Base   $3  Head
FUN
__profile__comment__tui_table() {
  __profile__comment__tui_table__name="$(@unwrap "$1")"
  tui__rule 4
  tui__row "$__profile__comment__tui_table__name" measure base head delta
  tui__rule 4
  @foreachi __profile__comment__tui_rows "$(@get "$3" "$__profile__comment__tui_table__name")" "$(@get "$2" "$__profile__comment__tui_table__name" "$(@arr)")"
  tui__rule 4
}

: <<'FUN'
@foreachi callback: one table row per measure of the head row <row> at
<index>, against the base row at the same index when there is one.

  $1  Head row   $2  Index   $3  Base rows
FUN
__profile__comment__tui_rows() {
  @foreach __profile__comment__tui_row "$(@keys "$1")" "$1" "$2" "$3"
}

: <<'FUN'
@foreach callback: one table row for the wrapped <measure> of the head row.

  $1  The measure, wrapped   $2  Head row   $3  Index   $4  Base rows
FUN
__profile__comment__tui_row() {
  __profile__comment__tui_row__measure="$(@unwrap "$1")"
  if @is_false "$(profile__is_measure "$__profile__comment__tui_row__measure")"; then
    return 0
  fi
  __profile__comment__tui_row__base="$(@get "$4" ".[$3].\"$__profile__comment__tui_row__measure\"" '')"
  __profile__comment__tui_row__head="$(@get "$2" "$__profile__comment__tui_row__measure")"
  tui__row \
    "ops $(@get "$2" '.command')" \
    "$__profile__comment__tui_row__measure" \
    "${__profile__comment__tui_row__base:--}" \
    "$__profile__comment__tui_row__head" \
    "$(__profile__comment__delta "$__profile__comment__tui_row__base" "$__profile__comment__tui_row__head")"
}

: <<'FUN'
The signed difference <head> minus <base>, or "-" when there is no base.

  __profile__comment__delta 2510 2343  ->  -167
  __profile__comment__delta 100 120    ->  +20
  __profile__comment__delta "" 120     ->  -
FUN
__profile__comment__delta() {
  if ! @defined "$1"; then
    printf -- '-\n'
    return 0
  fi

  __profile__comment__delta__diff=$(($2 - $1))
  if [ "$__profile__comment__delta__diff" -gt 0 ]; then
    printf '+%d\n' "$__profile__comment__delta__diff"
  else
    printf '%d\n' "$__profile__comment__delta__diff"
  fi
}

: <<'FUN'
@foreach callback: the markdown table of the wrapped <profiler>, under its
heading.

  $1  The profiler, wrapped   $2  Base   $3  Head
FUN
__profile__comment__markdown_table() {
  __profile__comment__markdown_table__name="$(@unwrap "$1")"
  printf '## %s per command\n\n' "$__profile__comment__markdown_table__name"
  println "| command | measure | base | head | delta |"
  println "|---|---|---:|---:|---:|"
  @foreachi __profile__comment__markdown_rows "$(@get "$3" "$__profile__comment__markdown_table__name")" "$(@get "$2" "$__profile__comment__markdown_table__name" "$(@arr)")"
  printf '\n'
}

: <<'FUN'
@foreachi callback: one markdown row per measure of the head row <row> at
<index>, against the base row at the same index.

  $1  Head row   $2  Index   $3  Base rows
FUN
__profile__comment__markdown_rows() {
  @foreach __profile__comment__markdown_row "$(@keys "$1")" "$1" "$2" "$3"
}

: <<'FUN'
@foreach callback: one markdown row for the wrapped <measure> of the head
row.

  $1  The measure, wrapped   $2  Head row   $3  Index   $4  Base rows
FUN
__profile__comment__markdown_row() {
  __profile__comment__markdown_row__measure="$(@unwrap "$1")"
  if @is_false "$(profile__is_measure "$__profile__comment__markdown_row__measure")"; then
    return 0
  fi
  __profile__comment__markdown_row__base="$(@get "$4" ".[$3].\"$__profile__comment__markdown_row__measure\"" '')"
  __profile__comment__markdown_row__head="$(@get "$2" "$__profile__comment__markdown_row__measure")"
  # shellcheck disable=SC2016  # the backticks are markdown, not a command
  printf '| `ops %s` | %s | %s | %s | %s |\n' \
    "$(@get "$2" '.command')" \
    "$__profile__comment__markdown_row__measure" \
    "${__profile__comment__markdown_row__base:--}" \
    "$__profile__comment__markdown_row__head" \
    "$(__profile__comment__delta "$__profile__comment__markdown_row__base" "$__profile__comment__markdown_row__head")"
}

: <<'FUN'
The gate's verdict for the comment: one line when the head is within the
merge base and the ceilings, otherwise one bullet per breach.

  $1  The breaches, as profile__breaches prints them
FUN
__profile__comment__verdict() {
  if [ "$(@len "$1")" -eq 0 ]; then
    println "Within $(profile__base_name) and \`.ops/config/profiling.yaml\`'s ceilings."
    return 0
  fi

  println "**Over the gate:**"
  @foreach __profile__comment__breach_bullet "$1"
}

: <<'FUN'
@foreach callback: one markdown bullet for a wrapped breach line.
FUN
__profile__comment__breach_bullet() {
  printf -- '- %s\n' "$(@unwrap "$1")"
}

: <<'FUN'
The comment's last paragraph: where the numbers came from and what fails
the job. Under the variant both columns are this head's, and the base sha
goes unread.

  $1  The base sha   $2  This head's short sha
FUN
__profile__comment__source() {
  if @defined "$(profile__variant)"; then
    println "Counted by the profilers \`.ops/config/profiling.yaml\` names, on this head \`$2\`: the base column as is, the head column under \`$(profile__variant)\`; rewritten on every pipeline of this review. The job fails the pipeline when \`$(profile__variant)\` makes a command cost more, or fail where it passed, or when a command costs more than the declaration allows."
  else
    println "Counted by the profilers \`.ops/config/profiling.yaml\` names, on the merge base \`$(printf '%.7s' "$1")\` and this head \`$2\`; rewritten on every pipeline of this review. The job fails the pipeline when a command costs more than it did on the merge base, fails where the merge base's run passed, or costs more than the declaration allows."
  fi
}
