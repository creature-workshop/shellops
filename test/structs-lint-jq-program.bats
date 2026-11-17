#!/usr/bin/env bats
# Covers the jq-program check through __structs__lint__jq_program__run and
# through cli/lint: a file whose name ends in .jq and a call of the jq verb
# are findings, and under --added-only or --added-since only the ones the
# run's diff adds.

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/_jq_program.sh"
}

# Commits everything in the repository at <repo> as its baseline, so that
# what a case stages afterwards is the whole staged diff.
commit_baseline() {
  git -C "$1" init --quiet
  git -C "$1" config user.email lint@example.com
  git -C "$1" config user.name Lint
  git -C "$1" add -A
  git -C "$1" commit --quiet -m baseline
}

@test "__structs__lint__jq_program__run: a file whose name ends in .jq is a finding at its first line" {
  __f="$(fixture names.jq <<'FIX'
# The name of every item.
[.items[].name]
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:1: a jq program"
}

@test "__structs__lint__jq_program__run: a .jq file with the allow marker in a comment line is accepted" {
  __f="$(fixture kept.jq <<'FIX'
# The name of every item.
# jq-program-check: allow -- the structs backend runs this filter itself
[.items[].name]
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "__structs__lint__jq_program__run: the marker inside a jq string is not an allow marker" {
  __f="$(fixture string.jq <<'FIX'
"# jq-program-check: allow" as $marker | [.items[].name]
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:1:"
}

@test "__structs__lint__jq_program__run: every .jq file is reported, marked ones left out" {
  __a="$(fixture first.jq <<'FIX'
.a
FIX
)"
  __b="$(fixture marked.jq <<'FIX'
# jq-program-check: allow -- kept for the backend
.b
FIX
)"
  __c="$(fixture last.jq <<'FIX'
.c
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__a" "$__b" "$__c"
  assert_failure
  assert_output --partial "$__a:1:"
  refute_output --partial "$__b:"
  assert_output --partial "$__c:1:"
}

@test "__structs__lint__jq_program__run: a call of the verb in command position is a finding on its line" {
  __f="$(fixture call.sh <<'FIX'
names() {
  @jq __names__out "$SHELLOPS_DIR/lib/items/names.jq" "$1"
  println "$__names__out"
}
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "runs a jq program"
  refute_output --partial "$__f:3:"
}

@test "__structs__lint__jq_program__run: a call after an operator, in a substitution or handed to another command is a finding" {
  __f="$(fixture forms.sh <<'FIX'
names() {
  [ -n "$1" ] && @jq __names__out "$__names__FILTER" "$1"
  __names__text="$(printing @jq "$__names__FILTER" "$1")"
  run @jq __names__out "$__names__FILTER" "$1"
}
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:3:"
  assert_output --partial "$__f:4:"
}

@test "__structs__lint__jq_program__run: the verb named in a heredoc, a comment or a message is not a call" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
Usage: @jq "$script_file" "$struct"
DOC
names() {
  # @jq "$__names__FILTER" "$1" is the call this function stands in for.
  error "@jq: $__names__FILTER produced no result"
  @get __names__out "$1" '.items'
}
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "__structs__lint__jq_program__run: a file under lib/structs may call the verb" {
  __f="$(fixture lib/structs/extra.sh <<'FIX'
__structs__extra() {
  @jq __structs__extra__out "$__structs__EXTRA" "$1"
}
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "__structs__lint__jq_program__run: an allow marker on the line keeps the call" {
  __f="$(fixture allow.sh <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"  # jq-program-check: allow -- no verb sorts by two keys
}
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "__structs__lint__jq_program__run: an allow marker within three lines above keeps the call, and one further up does not" {
  __f="$(fixture above.sh <<'FIX'
names() {
  # jq-program-check: allow -- no verb sorts by two keys
  @jq __names__out "$__names__FILTER" "$1"
  println "$__names__out"
  println "$__names__out"
  @jq __names__again "$__names__FILTER" "$1"
}
FIX
)"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$__f"
  assert_failure
  refute_output --partial "$__f:3:"
  assert_output --partial "$__f:6:"
}

@test "__structs__lint__jq_program__run: under added_only a .jq file the staged diff adds is a finding, and a tracked one whose first line changed is not" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  commit_baseline "$PROJ"

  printf '.edited\n' > "$PROJ/lib/items/tracked.jq"
  printf '.new\n' > "$PROJ/lib/items/added.jq"
  git -C "$PROJ" add -A

  @obj added_only '.added_only' true
  run __structs__lint__jq_program__run "$added_only" \
    "$PROJ/lib/items/tracked.jq" \
    "$PROJ/lib/items/added.jq"
  assert_failure
  assert_output --partial "$PROJ/lib/items/added.jq:1:"
  refute_output --partial "tracked.jq"
}

@test "__structs__lint__jq_program__run: under added_only a staged .jq file named from the repository root is a finding" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf 'x\n' > "$PROJ/README"
  commit_baseline "$PROJ"

  printf '.new\n' > "$PROJ/lib/items/added.jq"
  git -C "$PROJ" add -A
  cd "$PROJ"

  @obj added_only '.added_only' true
  run __structs__lint__jq_program__run "$added_only" lib/items/added.jq
  assert_failure
  assert_output --partial "lib/items/added.jq:1:"
}

@test "__structs__lint__jq_program__run: without added_only a tracked .jq file is a finding" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  commit_baseline "$PROJ"

  @obj empty
  run __structs__lint__jq_program__run "$empty" "$PROJ/lib/items/tracked.jq"
  assert_failure
  assert_output --partial "$PROJ/lib/items/tracked.jq:1:"
}

@test "cli: --added-only fails on a .jq file the staged diff adds" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  commit_baseline "$PROJ"

  printf '.new\n' > "$PROJ/lib/items/added.jq"
  git -C "$PROJ" add -A

  run "$SHELLOPS_DIR/cli/lint" --added-only --check jq-program \
    "$PROJ/lib/items/tracked.jq" \
    "$PROJ/lib/items/added.jq"
  assert_failure
  assert_output --partial "added.jq:1: a jq program"
  assert_output --partial "No jq programs"
  refute_output --partial "tracked.jq"
}

@test "cli: --added-only fails on a call the staged diff adds outside lib/structs, and not on the call beside it" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  __baseline="$(cat <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
}
FIX
)"
  __staged="$(cat <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
}

ages() {
  @jq __ages__out "$__ages__FILTER" "$1"
}
FIX
)"
  stage_over_baseline "$PROJ" lib/items/api.sh "$__baseline" "$__staged"

  run "$SHELLOPS_DIR/cli/lint" --added-only --check jq-program "$PROJ/$STAGED_FILE"
  assert_failure
  assert_output --partial "api.sh:6:"
  assert_output --partial "runs a jq program"
  refute_output --partial "api.sh:2:"
}

@test "cli: --added-only passes when the staged diff adds no jq program to a tree that has them" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  cat > "$PROJ/lib/items/api.sh" <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
}
FIX
  commit_baseline "$PROJ"

  printf '.edited\n' > "$PROJ/lib/items/tracked.jq"
  cat > "$PROJ/lib/items/api.sh" <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
  println "$__names__out"
}
FIX
  git -C "$PROJ" add -A

  run "$SHELLOPS_DIR/cli/lint" --added-only --check jq-program \
    "$PROJ/lib/items/api.sh" \
    "$PROJ/lib/items/tracked.jq"
  assert_success
}

@test "cli: --added-only passes on a call the staged diff adds under lib/structs" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  __baseline="$(cat <<'FIX'
__structs__extra() {
  println "$1"
}
FIX
)"
  __staged="$(cat <<'FIX'
__structs__extra() {
  @jq __structs__extra__out "$__structs__EXTRA" "$1"
  println "$1"
}
FIX
)"
  stage_over_baseline "$PROJ" lib/structs/extra.sh "$__baseline" "$__staged"

  run "$SHELLOPS_DIR/cli/lint" --added-only --check jq-program "$PROJ/$STAGED_FILE"
  assert_success
}

@test "__structs__lint__jq_program__run: under added_since a .jq file the commits since the ref added is a finding, and a tracked one they edited is not" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  commit_baseline "$PROJ"
  __base="$(git -C "$PROJ" rev-parse HEAD)"

  printf '.edited\n' > "$PROJ/lib/items/tracked.jq"
  printf '.new\n' > "$PROJ/lib/items/added.jq"
  git -C "$PROJ" add -A
  git -C "$PROJ" commit --quiet -m head

  @wrap added_since "$__base"
  @obj first '.added_since' "$added_since"
  run __structs__lint__jq_program__run "$first" \
    "$PROJ/lib/items/tracked.jq" \
    "$PROJ/lib/items/added.jq"
  assert_failure
  assert_output --partial "$PROJ/lib/items/added.jq:1:"
  refute_output --partial "tracked.jq"
}

@test "cli: --added-since fails on a .jq file and on a call the commits since the ref added, and not on what the ref already had" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  cat > "$PROJ/lib/items/api.sh" <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
}
FIX
  commit_baseline "$PROJ"
  __base="$(git -C "$PROJ" rev-parse HEAD)"

  printf '.new\n' > "$PROJ/lib/items/added.jq"
  cat > "$PROJ/lib/items/api.sh" <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
}

ages() {
  @jq __ages__out "$__ages__FILTER" "$1"
}
FIX
  git -C "$PROJ" add -A
  git -C "$PROJ" commit --quiet -m head

  run "$SHELLOPS_DIR/cli/lint" --added-since "$__base" --check jq-program
  assert_failure
  assert_output --partial "added.jq:1: a jq program"
  assert_output --partial "api.sh:6:"
  refute_output --partial "api.sh:2:"
  refute_output --partial "tracked.jq"
}

@test "cli: --added-since passes when the commits since the ref added no jq program to a tree that has them" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$PROJ/lib/items"
  printf '.old\n' > "$PROJ/lib/items/tracked.jq"
  cat > "$PROJ/lib/items/api.sh" <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
}
FIX
  commit_baseline "$PROJ"
  __base="$(git -C "$PROJ" rev-parse HEAD)"

  printf '.edited\n' > "$PROJ/lib/items/tracked.jq"
  cat > "$PROJ/lib/items/api.sh" <<'FIX'
names() {
  @jq __names__out "$__names__FILTER" "$1"
  println "$__names__out"
}
FIX
  git -C "$PROJ" add -A
  git -C "$PROJ" commit --quiet -m head

  run "$SHELLOPS_DIR/cli/lint" --added-since "$__base" --check jq-program
  assert_success
}
