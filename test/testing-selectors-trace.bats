#!/usr/bin/env bats
# The project helpers set $PROJ inside a bats subshell:
# shellcheck disable=SC2030,SC2031

# The trace selector (lib/testing/selectors/trace): which map it selects by,
# and what it selects and claims for a diff against that map's commit. Every
# case builds a small git history and stages a map in the map directory.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/selectors/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_TRACE_DIR="$TEST_TMP/trace"
  SUITES='{"unit":{"runner":"bats","root":"test","glob":"*.bats"}}'
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
  return 0
}

# A repository at its first commit: lib/a.sh, lib/b.sh, lib/d.sh and a test
# for each, plus lib/e.sh and its test for the main-moved case. The commit
# is M, the one the map is recorded at.
make_repo() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  git -C "$TEST_PROJ" init -q -b main
  git -C "$TEST_PROJ" config user.email t@example.com
  git -C "$TEST_PROJ" config user.name t
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/test" "$TEST_PROJ/docs"
  for f in a b d e; do
    printf 'x\n' > "$TEST_PROJ/lib/$f.sh"
    printf 'x\n' > "$TEST_PROJ/test/$f.bats"
  done
  printf 'x\n' > "$TEST_PROJ/docs/guide.md"
  git -C "$TEST_PROJ" add -A
  git -C "$TEST_PROJ" commit -q -m "M"
  M="$(git -C "$TEST_PROJ" rev-parse HEAD)"
  cd "$TEST_PROJ" || return 1
}

# A map recorded at commit <sha>, at <recorded_at>, as file <name>: a.bats
# reads lib/a.sh and probed for lib/new.sh; b.bats reads lib/b.sh; d.bats
# reads lib/d.sh; e.bats reads lib/e.sh.
stage_map() {
  mkdir -p "$TESTING_TRACE_DIR"
  cat > "$TESTING_TRACE_DIR/$3" <<JSON
{ "commit": $1, "recorded_at": "$2", "tracer": "strace",
  "suites": { "unit": { "runner": "bats", "tests": {
    "test/a.bats": { "commit": $1, "status": "passed", "reads": ["lib/a.sh", "test/a.bats"], "probes": ["lib/new.sh"], "execs": [], "connects": [] },
    "test/b.bats": { "commit": $1, "status": "passed", "reads": ["lib/b.sh", "test/b.bats"], "probes": [], "execs": [], "connects": [] },
    "test/d.bats": { "commit": $1, "status": "passed", "reads": ["lib/d.sh", "test/d.bats"], "probes": [], "execs": [], "connects": [] },
    "test/e.bats": { "commit": $1, "status": "passed", "reads": ["lib/e.sh", "test/e.bats"], "probes": [], "execs": [], "connects": [] } } } } }
JSON
}

# A map at M, recorded now.
stage_current_map() {
  stage_map "\"$M\"" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" 20260918T200000Z-current.json
}

commit_all() {
  git -C "$TEST_PROJ" add -A
  git -C "$TEST_PROJ" commit -q -m "$1"
}

select_for() {
  @arr __select_for__arr_1
  @arr __select_for__arr_2
  @obj __select_for__obj_3
  @obj __select_for__obj_4 '.names' "$__select_for__arr_1" '.added' "$__select_for__arr_2" '.areas' "$__select_for__obj_3" '.suites' "$SUITES"
  testing__selectors__select trace "$1" "$__select_for__obj_4"
}

@test "trace: loaded at import as a ground truth" {
  run testing__selectors__names
  assert_struct '["areas","trace"]'
  run testing__selectors__confidence trace
  assert_output ground_truth
}

@test "trace: a modified read selects the test that read it, and the file is claimed" {
  make_repo
  stage_current_map
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats"]}'
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/a.sh"]'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '[]'
  assert_equal "$(jq -c '.known' <<< "$output")" '{"unit":["test/a.bats","test/b.bats","test/d.bats","test/e.bats"]}'
}

@test "trace: an added file a test probed for selects that test; one nothing probed for is unclaimed" {
  make_repo
  stage_current_map
  printf 'n\n' > lib/new.sh
  printf 'z\n' > lib/zzz.sh
  commit_all "add new"

  run --separate-stderr select_for '["lib/new.sh","lib/zzz.sh"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats"]}'
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/new.sh"]'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '["lib/zzz.sh"]'
}

@test "trace: a deleted read selects the test that read it" {
  make_repo
  stage_current_map
  git -C "$TEST_PROJ" rm -q lib/d.sh
  commit_all "drop d"

  run --separate-stderr select_for '["lib/d.sh"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/d.bats"]}'
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/d.sh"]'
}

@test "trace: a changed test file selects itself, and a new test file under a suite root is selected and claimed" {
  make_repo
  stage_current_map
  printf 'y\n' > test/b.bats
  printf 'c\n' > test/c.bats
  commit_all "tests"

  run --separate-stderr select_for '["test/b.bats","test/c.bats"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/b.bats","test/c.bats"]}'
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["test/b.bats","test/c.bats"]'
}

@test "trace: a file the map has no record of is unclaimed and selects nothing" {
  make_repo
  stage_current_map
  printf 'y\n' > docs/guide.md
  commit_all "docs"

  run --separate-stderr select_for '["docs/guide.md"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{}'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '["docs/guide.md"]'
}

@test "trace: the diff is against the map's commit, so a change that landed between it and the review's base is selected too" {
  make_repo
  stage_current_map
  # main moves past M: e changes. Then the review branches from there and
  # changes a. The review's own diff is lib/a.sh alone.
  printf 'y\n' > lib/e.sh
  commit_all "main moves"
  git -C "$TEST_PROJ" switch -q -c review
  printf 'y\n' > lib/a.sh
  commit_all "review edits a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats","test/e.bats"]}'
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/a.sh"]'
}

@test "trace: a suite marked out_of_tree is never selected by the map nor a ground for a claim" {
  make_repo
  stage_current_map
  printf 'y\n' > lib/a.sh
  printf 'c\n' > test/c.bats
  commit_all "edit a, add c"
  SUITES='{"unit":{"runner":"bats","root":"test","glob":"*.bats","reach":"out_of_tree"}}'

  run --separate-stderr select_for '["lib/a.sh","test/c.bats"]'
  assert_success
  assert_equal "$(jq -c '{tests, claimed, unclaimed}' <<< "$output")" '{"tests":{},"claimed":[],"unclaimed":["lib/a.sh","test/c.bats"]}'
}

@test "trace: no map claims nothing" {
  make_repo
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  [[ "$stderr" == *"no usable map; claiming nothing"* ]]
  assert_equal "$(jq -c '{tests, claimed, unclaimed, known}' <<< "$output")" '{"tests":{},"claimed":[],"unclaimed":["lib/a.sh"],"known":{}}'
}

@test "trace: a map older than the age limit claims nothing" {
  make_repo
  stage_map "\"$M\"" "2026-01-01T00:00:00Z" 20260101T000000Z-old.json
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  [[ "$stderr" == *"older than 7 days"* ]]
  assert_equal "$(jq -c '.claimed' <<< "$output")" '[]'
}

@test "trace: a map recorded off the head's history is passed over for an older one on it" {
  make_repo
  stage_map "\"$M\"" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" 20260918T100000Z-ancestor.json
  git -C "$TEST_PROJ" switch -q -c elsewhere
  printf 'q\n' > lib/q.sh
  commit_all "elsewhere"
  ELSEWHERE="$(git -C "$TEST_PROJ" rev-parse HEAD)"
  git -C "$TEST_PROJ" switch -q main
  stage_map "\"$ELSEWHERE\"" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" 20260918T200000Z-elsewhere.json
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  [[ "$stderr" == *"is not in the head's history"* ]]
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats"]}'
}

@test "trace: a map recorded outside CI names no commit and claims nothing" {
  make_repo
  stage_map null "$(date -u +%Y-%m-%dT%H:%M:%SZ)" 20260918T200000Z-local.json
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  [[ "$stderr" == *"names no commit"* ]]
  assert_equal "$(jq -c '.claimed' <<< "$output")" '[]'
}

# A map at M, recorded now, noted on M in git rather than staged in the
# directory.
note_current_map() {
  stage_current_map
  testing__trace__note_emit "$(cat "$TESTING_TRACE_DIR/20260918T200000Z-current.json")" > /dev/null
  rm -rf "$TESTING_TRACE_DIR"
}

@test "trace: selects by the map noted on the head's history, with no map in the directory" {
  make_repo
  note_current_map
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  assert_equal "$(jq -c '{tests, claimed}' <<< "$output")" '{"tests":{"unit":["test/a.bats"]},"claimed":["lib/a.sh"]}'
}

@test "trace: a noted map older than the age limit is passed over for the directory" {
  make_repo
  stage_map "\"$M\"" "2026-01-01T00:00:00Z" 20260101T000000Z-old.json
  testing__trace__note_emit "$(cat "$TESTING_TRACE_DIR/20260101T000000Z-old.json")" > /dev/null
  rm -rf "$TESTING_TRACE_DIR"
  stage_current_map
  printf 'y\n' > lib/a.sh
  commit_all "edit a"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  [[ "$stderr" == *"older than 7 days"* ]]
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/a.sh"]'
}

@test "trace: a shallow clone whose history stops short of the age limit selects by no map and says how to fetch it, and selects by the map once the history is fetched" {
  make_repo
  stage_current_map
  testing__trace__note_emit "$(cat "$TESTING_TRACE_DIR/20260918T200000Z-current.json")" > /dev/null
  rm "$TESTING_TRACE_DIR"/*.json
  for n in one two three; do
    printf '%s\n' "$n" > "lib/pad-$n.sh"
    commit_all "pad $n"
  done
  printf 'y\n' > lib/a.sh
  commit_all "edit a"
  git init -q --bare -b trunk "$TEST_TMP/origin.git"
  git -C "$TEST_PROJ" remote add origin "$TEST_TMP/origin.git"
  git -C "$TEST_PROJ" push -q origin HEAD:trunk "$(testing__trace__notes_ref)"
  git clone -q --depth 1 "file://$TEST_TMP/origin.git" "$TEST_TMP/shallow"
  export PROJ="$TEST_TMP/shallow"
  cd "$PROJ" || return 1
  testing__trace__notes_fetch
  assert_equal "$(git rev-list --count HEAD)" "1"

  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{}'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '["lib/a.sh"]'
  [[ "$stderr" == *"stops short of the map age limit"* ]]
  [[ "$stderr" == *"git fetch --unshallow origin"* ]]

  testing__trace__history_fetch
  run --separate-stderr select_for '["lib/a.sh"]'
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats"]}'
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/a.sh"]'
  refute_line --partial "no usable map"
}
