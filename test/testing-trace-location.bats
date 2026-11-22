#!/usr/bin/env bats

# Where the trace map lives (lib/testing/trace/location.sh): the map
# directory, the file a map is written as, the newest map read back, and
# the schema every map is held to on both sides.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/trace/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_TRACE_DIR="$TEST_TMP/trace"
  make_repo
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

# A hand-written map at <dir>/<name>, its commit <sha>.
stage_map() {
  mkdir -p "$TESTING_TRACE_DIR"
  printf '{"commit":"%s","recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}\n' "$2" \
    > "$TESTING_TRACE_DIR/$1"
}

@test "map_emit: writes a map the schema accepts, named for when and where it was recorded" {
  map='{"commit":"9fa43442abcdef","recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}'
  run testing__trace__map_emit "$map"
  assert_success
  assert_line "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json"
  [ -f "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json" ]
}

@test "map_emit: refuses a map the schema rejects, and writes nothing" {
  run testing__trace__map_emit '{"commit":null,"suites":{}}'
  assert_failure
  assert_output --partial "refusing to write a map"
  [ ! -d "$TESTING_TRACE_DIR" ]
}

@test "latest_map: the newest map the directory holds, skipping one that does not read" {
  stage_map 20260901T000000Z-aaaaaaaa.json aaaaaaaa
  stage_map 20260918T000000Z-bbbbbbbb.json bbbbbbbb
  printf 'not a map\n' > "$TESTING_TRACE_DIR/20260919T000000Z-cccccccc.json"

  run --separate-stderr testing__trace__latest_map
  assert_success
  @get commit "$output" '.commit'
  assert_equal "$commit" bbbbbbbb
  assert_stderr --partial "skipping unreadable map"
}

@test "latest_map: nothing when no map has been recorded" {
  run testing__trace__latest_map
  assert_success
  assert_output ""
}

@test "map: the map fixture validates against the map schema" {
  run @validate "$(cat "$SHELLOPS_DIR/lib/testing/trace/map.fixture.json")" "$SHELLOPS_DIR/schema/testing-trace.schema.json"
  assert_success
}

# A repository at one commit, as PROJ, whose HEAD a note can be attached to.
# Every case gets one in setup, so the newest map is the case's own and never
# a note the checkout running the suite happens to carry.
make_repo() {
  TEST_PROJ="$TEST_TMP/repo"
  git init -q -b main "$TEST_PROJ"
  git -C "$TEST_PROJ" config user.email t@t
  git -C "$TEST_PROJ" config user.name t
  git -C "$TEST_PROJ" commit -q --allow-empty -m M
  export PROJ="$TEST_PROJ"
  M="$(git -C "$TEST_PROJ" rev-parse HEAD)"
}

a_map_at() {
  printf '{"commit":%s,"recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}\n' "$1"
}

@test "note_emit: notes the map on the commit it was recorded at, and prints the commit" {
  run testing__trace__note_emit "$(a_map_at "\"$M\"")"
  assert_success
  assert_line "$M"
  assert_equal "$(text_at "$(git -C "$TEST_PROJ" notes --ref testing-trace show "$M")" .commit)" "$M"
}

@test "note_emit: refuses a map that names no commit" {
  run testing__trace__note_emit "$(a_map_at null)"
  assert_failure
  assert_output --partial "names no commit"
  run git -C "$TEST_PROJ" notes --ref testing-trace list
  assert_output ""
}

@test "noted_map / latest_map: the map noted on the head's history comes before the directory" {
  stage_map 20260919T000000Z-dddddddd.json dddddddd
  testing__trace__note_emit "$(a_map_at "\"$M\"")" > /dev/null

  run testing__trace__noted_map
  assert_success
  @get commit "$output" '.commit'
  assert_equal "$commit" "$M"

  run testing__trace__latest_map
  assert_success
  @get output_commit "$output" '.commit'
  assert_equal "$output_commit" "$M"
}

@test "noted_map: nothing when no commit on the history carries a note, and the directory answers" {
  stage_map 20260919T000000Z-dddddddd.json dddddddd

  run testing__trace__noted_map
  assert_success
  assert_output ""

  run testing__trace__latest_map
  assert_success
  @get commit "$output" '.commit'
  assert_equal "$commit" dddddddd
}

@test "noted_map: a note the schema rejects is skipped with a warning" {
  printf 'not a map\n' > "$TEST_TMP/bad"
  git -C "$TEST_PROJ" notes --ref testing-trace add -F "$TEST_TMP/bad" "$M"

  run testing__trace__noted_map
  assert_success
  assert_line --partial "does not read"
}

@test "notes_fetch: brings the remote's notes into the clone, and a remote without notes is nothing to fetch" {
  git init -q --bare -b main "$TEST_TMP/elsewhere.git"
  git -C "$TEST_PROJ" remote add origin "$TEST_TMP/elsewhere.git"

  run testing__trace__notes_fetch
  assert_success

  git -C "$TEST_PROJ" push -q origin main
  testing__trace__note_emit "$(a_map_at "\"$M\"")" > /dev/null
  git -C "$TEST_PROJ" push -q origin "$(testing__trace__notes_ref)"
  git -C "$TEST_PROJ" update-ref -d "$(testing__trace__notes_ref)"

  run testing__trace__notes_fetch
  assert_success
  run testing__trace__noted_map
  @get commit "$output" '.commit'
  assert_equal "$commit" "$M"
}

@test "notes_fetch: a map noted here and not pushed stays noted after a fetch, and the push sends it" {
  git init -q --bare -b main "$TEST_TMP/elsewhere.git"
  git -C "$TEST_PROJ" remote add origin "$TEST_TMP/elsewhere.git"
  testing__trace__note_emit "$(a_map_at "\"$M\"")" > /dev/null
  git -C "$TEST_PROJ" push -q origin main "$(testing__trace__notes_ref)"
  git -C "$TEST_PROJ" commit -q --allow-empty -m N
  N="$(git -C "$TEST_PROJ" rev-parse HEAD)"
  testing__trace__note_emit "$(a_map_at "\"$N\"")" > /dev/null

  run testing__trace__notes_fetch
  assert_success
  run testing__trace__noted_map
  @get commit "$output" '.commit'
  assert_equal "$commit" "$N"

  run testing__trace__notes_push
  assert_success
  run git -C "$TEST_TMP/elsewhere.git" notes --ref testing-trace show "$N"
  assert_success
}

@test "notes_push: sends the clone's notes to the remote, and a clone holding no notes pushes nothing" {
  git init -q --bare -b main "$TEST_TMP/elsewhere.git"
  git -C "$TEST_PROJ" remote add origin "$TEST_TMP/elsewhere.git"
  git -C "$TEST_PROJ" push -q origin main

  run testing__trace__notes_push
  assert_success
  run git -C "$TEST_TMP/elsewhere.git" rev-parse --verify --quiet "$(testing__trace__notes_ref)"
  assert_failure

  testing__trace__note_emit "$(a_map_at "\"$M\"")" > /dev/null
  run testing__trace__notes_push
  assert_success
  assert_equal "$(git -C "$TEST_TMP/elsewhere.git" rev-parse "$(testing__trace__notes_ref)")" "$(git -C "$TEST_PROJ" rev-parse "$(testing__trace__notes_ref)")"
}

@test "notes_push: a clone that git cannot read fails, and says so" {
  mkdir -p "$TEST_TMP/outside"

  PROJ="$TEST_TMP/outside" run testing__trace__notes_push
  assert_failure
  assert_output --partial "git cannot read this clone"
}

@test "notes_push: a remote that cannot be reached fails" {
  git -C "$TEST_PROJ" remote add origin "$TEST_TMP/nowhere.git"
  testing__trace__note_emit "$(a_map_at "\"$M\"")" > /dev/null

  run testing__trace__notes_push
  assert_failure
}

@test "map_path: the file a map is written as, under the map directory" {
  run testing__trace__map_path "$(a_map_at '"9fa43442abcdef"')"
  assert_success
  assert_output "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json"
}

@test "keep: writes the map to its one file, quietly, each write replacing the last; a map naming no commit is not noted" {
  run testing__trace__keep "$(a_map_at null)"
  assert_success
  assert_output ""
  later='{"commit":null,"recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{"unit":{"runner":"bats","tests":{}}}}'
  run testing__trace__keep "$later"
  assert_success
  assert_output ""
  assert_equal "$(testing__trace__map_files | wc -l | tr -d ' ')" 1
  @get suites "$(testing__trace__latest_map)" '.suites'
  assert_equal "$(json_of "$suites")" '{"unit":{"runner":"bats","tests":{}}}'

}

@test "keep: notes the map on the commit it names" {
  run testing__trace__keep "$(a_map_at "\"$M\"")"
  assert_success
  assert_output ""
  assert_equal "$(text_at "$(git -C "$TEST_PROJ" notes --ref testing-trace show "$M")" .commit)" "$M"
}

@test "keep: refuses a map the schema rejects, and the map kept before it stands" {
  testing__trace__keep "$(a_map_at null)"

  run testing__trace__keep '{"commit":null,"suites":"half"}'
  assert_failure
  assert_output --partial "refusing to keep a map"
  @get commit "$(testing__trace__latest_map)" '.commit'
  assert_equal "$commit" null
}

@test "map_age_days and map_cutoff: the age limit in days, and the cutoff that many days ago as a UTC timestamp" {
  run testing__trace__map_age_days
  assert_output "7"
  run testing__trace__map_cutoff
  assert_success
  [[ "$output" == 20??-??-??T??:??:??Z ]]
  [[ "$output" < "$(date -u +%Y-%m-%dT%H:%M:%SZ)" ]]
}

@test "history_fetch: a shallow clone's history reaches back to the map cutoff afterwards, and a full clone is left as it is" {
  git -C "$TEST_PROJ" commit -q --allow-empty -m N
  git init -q --bare -b trunk "$TEST_TMP/elsewhere.git"
  git -C "$TEST_PROJ" remote add origin "$TEST_TMP/elsewhere.git"
  git -C "$TEST_PROJ" push -q origin HEAD:trunk
  git clone -q --depth 1 "file://$TEST_TMP/elsewhere.git" "$TEST_TMP/shallow"
  assert_equal "$(git -C "$TEST_TMP/shallow" rev-list --count HEAD)" "1"
  GIT_REPO="$TEST_TMP/shallow" run git__history_reaches "$(testing__trace__map_cutoff)"
  assert_output "false"

  GIT_REPO="$TEST_TMP/shallow" run testing__trace__history_fetch
  assert_success
  assert_equal "$(git -C "$TEST_TMP/shallow" rev-list --count HEAD)" "2"
  GIT_REPO="$TEST_TMP/shallow" run git__history_reaches "$(testing__trace__map_cutoff)"
  assert_output "true"

  run testing__trace__history_fetch
  assert_success
  assert_equal "$(git -C "$TEST_PROJ" rev-list --count HEAD)" "2"
}
