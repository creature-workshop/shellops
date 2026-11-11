#!/usr/bin/env bats

# The record-escapes action's gates and rendering. The join itself is covered
# by test/testing-escapes.bats; these cases stop before any network call.

setup() {
  load helpers/json_setup.bash
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID FORGE_PR_TOKEN FORGE_ADMIN_TOKEN LINEAR_API_KEY
  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

run_action() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    "$SHELLOPS_DIR/actions/testing/record-escapes"
}

@test "record-escapes: no review context is a skip" {
  run_action
  assert_success
  assert_output --partial "No code review context, skipping."
}

@test "record-escapes: no token is a skip" {
  export FORGE_REVIEW_IID=42
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    FORGE_REVIEW_IID=42 \
    "$SHELLOPS_DIR/actions/testing/record-escapes"
  assert_success
  assert_output --partial "FORGE_PR_TOKEN not set, skipping."
}

# Runs main with the forge stubbed: comment listing returns an empty review,
# and the managed-comment sync prints the body it was handed on stderr so a
# test can read what was posted. Everything under $TEST_TMP stands in for the
# job's working tree.
run_main_with_stubbed_forge() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    TEST_TMP="$TEST_TMP" \
    REVIEW_TARGET="${REVIEW_TARGET:-main}" \
    TARGET_REPORTS="${TARGET_REPORTS:-}" \
    bash -uo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
forge__list_review_comments() { @arr __forge__list_review_comments__out; println "$__forge__list_review_comments__out"; }
forge__sync_managed_comment() { printf 'SYNCED: %s\n' "$4" >&2; printf '7\n'; }
forge__get_review() { @obj __forge__get_review__out '.base' "$REVIEW_TARGET"; println "$__forge__get_review__out"; }
forge__default_branch() { printf 'main\n'; }
target_reports() {
  printf 'TARGET REPORTS read for %s\n' "$2" >&2
  [ -n "$TARGET_REPORTS" ] || return 1
  printf '%s\n' "$TARGET_REPORTS"
}
cd "$TEST_TMP"
export FORGE_REVIEW_IID=42 FORGE_PR_TOKEN=tok
main
EOF
}

# A narrowed run's record, as the schema spells one, so the verdict can go
# back onto it.
write_record() {
  mkdir -p "$TESTING_METRICS_DIR"
  echo '{"run":{"id":"1","started_at":"2026-01-01T00:00:00Z","duration_seconds":5,"status":"passed","dispatch":false,"pipeline":"9","commit":"abc"},"selection":{"mode":"selected","areas":["lib.structs"],"reason":"impacted_areas","selected":1,"total":2},"suites":[{"suite":"unit","runner":"bats","selected":1,"total":2,"duration_seconds":5,"status":"passed","escape_key":"file-path","tests":["test/a.bats"]}]}' \
    > "$TESTING_METRICS_DIR/2026-01-01T00-00-00Z-1.json"
}

# An inert run's record, as the dispatch writes one: nothing selected, and a
# row per suite saying it ran nothing.
write_inert_record() {
  mkdir -p "$TESTING_METRICS_DIR"
  echo '{"run":{"id":"1","started_at":"2026-01-01T00:00:00Z","duration_seconds":1,"status":"passed","dispatch":false,"pipeline":"9","commit":"abc"},"selection":{"mode":"none","areas":["docs"],"reason":"no_impacted_tests","selected":0,"total":2},"suites":[{"suite":"unit","runner":"bats","selected":0,"total":2,"duration_seconds":0,"status":"passed","escape_key":"file-path","tests":[]}]}' \
    > "$TESTING_METRICS_DIR/2026-01-01T00-00-00Z-1.json"
}

# The verdict the record carries, or "none" when it carries none; one line
# per record file.
record_verdict() {
  for __record_verdict__file in "$TESTING_METRICS_DIR"/*.json; do
    __record_verdict__escapes="$(json_at "$(cat "$__record_verdict__file")" .escapes)"
    if [ "$__record_verdict__escapes" = null ]; then
      __record_verdict__escapes='"none"'
    fi
    println "$__record_verdict__escapes"
  done
}

# A narrowed run that ran as two shards of pipeline 9: the first ran
# test/a.bats, the second test/c.bats.
write_sharded_records() {
  mkdir -p "$TESTING_METRICS_DIR"
  echo '{"run":{"id":"1","started_at":"2026-01-01T00:00:00Z","duration_seconds":5,"status":"passed","dispatch":false,"pipeline":"9","commit":"abc","shard":{"index":1,"total":2}},"selection":{"mode":"selected","areas":["lib.structs"],"reason":"impacted_areas","selected":1,"total":3},"suites":[{"suite":"unit","runner":"bats","selected":1,"total":3,"duration_seconds":5,"status":"passed","escape_key":"file-path","tests":["test/a.bats"]}]}' \
    > "$TESTING_METRICS_DIR/2026-01-01T00-00-00Z-1.json"
  echo '{"run":{"id":"2","started_at":"2026-01-01T00:00:01Z","duration_seconds":4,"status":"passed","dispatch":false,"pipeline":"9","commit":"abc","shard":{"index":2,"total":2}},"selection":{"mode":"selected","areas":["lib.structs"],"reason":"impacted_areas","selected":1,"total":3},"suites":[{"suite":"unit","runner":"bats","selected":1,"total":3,"duration_seconds":4,"status":"passed","escape_key":"file-path","tests":["test/c.bats"]}]}' \
    > "$TESTING_METRICS_DIR/2026-01-01T00-00-01Z-2.json"
}

@test "record-escapes: no metrics record posts a no-verdict comment and fails" {
  run_main_with_stubbed_forge
  assert_failure
  assert_output --partial "SYNCED: ## No escape verdict"
  assert_output --partial "the impacted run left no metrics record"
  assert_output --partial "retry \`shellops/testing/escapes\`"
  assert_output --partial "No escape verdict: the impacted run left no metrics record"
}

@test "record-escapes: no junit report for a narrowed suite posts a no-verdict comment naming it, and fails" {
  write_record
  run_main_with_stubbed_forge
  assert_failure
  assert_output --partial "SYNCED: ## No escape verdict"
  assert_output --partial "the full suite left no junit report for unit under .ops/test-reports/<suite>"
  refute_output --partial "left no metrics record"
}

@test "record-escapes: a report in the wrong directory is still a missing report for its suite" {
  write_record
  mkdir -p "$TEST_TMP/.ops/test-reports"
  echo '<testsuites></testsuites>' > "$TEST_TMP/.ops/test-reports/bats.xml"
  run_main_with_stubbed_forge
  assert_failure
  assert_output --partial "left no junit report for unit"
}

@test "record-escapes: a record and a report with no failures is a clean verdict" {
  write_record
  mkdir -p "$TEST_TMP/.ops/test-reports/unit"
  echo '<testsuites></testsuites>' > "$TEST_TMP/.ops/test-reports/unit/bats.xml"
  run_main_with_stubbed_forge
  assert_success
  assert_output --partial "No would-be escapes."
  refute_output --partial "No escape verdict"
  assert_equal "$(json_of "$(record_verdict)")" '[]'
}

@test "record-escapes: the escapes found are the verdict on the run's record" {
  write_record
  write_escaping_report
  run_main_with_stubbed_forge
  assert_success
  assert_output --partial "wrote the verdict to"
  assert_equal "$(json_of "$(record_verdict)")" '["test/b.bats"]'
}

@test "record-escapes: a sharded run is judged as one run, and the verdict goes on every shard's record" {
  write_sharded_records
  mkdir -p "$TEST_TMP/.ops/test-reports/unit"
  cat > "$TEST_TMP/.ops/test-reports/unit/bats.xml" <<'XML'
<testsuites><testsuite name="test/c.bats"><testcase classname="test/c.bats" name="fails"><failure type="failure">boom</failure></testcase></testsuite><testsuite name="test/b.bats"><testcase classname="test/b.bats" name="fails"><failure type="failure">boom</failure></testcase></testsuite></testsuites>
XML
  run_main_with_stubbed_forge
  assert_success
  assert_output --partial "SYNCED:"
  refute_output --partial "test/c.bats"
  assert_equal "$(json_of "$(record_verdict | head -n 1)")" '["test/b.bats"]'
  assert_equal "$(json_of "$(record_verdict | tail -n 1)")" '["test/b.bats"]'
}

@test "record-escapes: a run that reaches no verdict leaves its record without one" {
  write_record
  run_main_with_stubbed_forge
  assert_failure
  assert_equal "$(record_verdict)" '"none"'
}

@test "record-escapes: a failure the selection skipped, in the suite's own report directory, is recorded" {
  write_record
  mkdir -p "$TEST_TMP/.ops/test-reports/unit"
  cat > "$TEST_TMP/.ops/test-reports/unit/bats.xml" <<'XML'
<testsuites><testsuite name="test/b.bats"><testcase classname="test/b.bats" name="fails"><failure type="failure">boom</failure></testcase></testsuite></testsuites>
XML
  run_main_with_stubbed_forge
  assert_success
  assert_output --partial "SYNCED: ## Would-be escape"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "Recorded 1 would-be escape(s)"
}

@test "record-escapes: a failure on a run that ran nothing is an escape, recorded on the run" {
  write_inert_record
  mkdir -p "$TEST_TMP/.ops/test-reports/unit"
  cat > "$TEST_TMP/.ops/test-reports/unit/bats.xml" <<'XML'
<testsuites><testsuite name="test/b.bats"><testcase classname="test/b.bats" name="fails"><failure type="failure">boom</failure></testcase></testsuite></testsuites>
XML
  run_main_with_stubbed_forge
  assert_success
  assert_output --partial "SYNCED: ## Would-be escape"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "Recorded 1 would-be escape(s)"
  assert_equal "$(json_of "$(record_verdict)")" '["test/b.bats"]'
}

@test "record-escapes: a run that ran nothing with no report for its suite carries no verdict" {
  write_inert_record
  run_main_with_stubbed_forge
  assert_failure
  assert_output --partial "SYNCED: ## No escape verdict"
  assert_output --partial "the full suite left no junit report for unit under .ops/test-reports/<suite>"
  assert_equal "$(record_verdict)" '"none"'
}

@test "record-escapes: the comment names each escaped test and the areas" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
record='{"selection":{"areas":["lib.structs"],"reason":"impacted_areas"},"run":{"pipeline":"9","commit":"abc"}}'
comment_body '["test/a.bats","test/b.bats"]' "$record"
EOF
  assert_success
  assert_output --partial "## Would-be escape"
  assert_output --partial "areas: lib.structs"
  assert_output --partial "- \`test/a.bats\`"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "the escape-free count restarts"
}

@test "record-escapes: the ticket title counts the tail beyond the first test" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
ticket_title '["test/a.bats","test/b.bats","test/c.bats"]' 42
ticket_title '["test/a.bats"]' 42
EOF
  assert_success
  assert_line --index 0 "Would-be escape: test/a.bats (+2 more) on !42"
  assert_line --index 1 "Would-be escape: test/a.bats on !42"
}

# Runs main with the forge and Linear stubbed: the teams list carries one
# team keyed as the manifest's linear-team, and issue creation prints the
# team id, title and body it was handed on stderr so a test can read what
# was filed.
run_main_with_stubbed_forge_and_linear() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    TEST_TMP="$TEST_TMP" \
    bash -uo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
forge__list_review_comments() { @arr __forge__list_review_comments__out; println "$__forge__list_review_comments__out"; }
forge__sync_managed_comment() { printf '7\n'; }
forge__get_review() { @obj __forge__get_review__out '.base' main; println "$__forge__get_review__out"; }
forge__default_branch() { printf 'main\n'; }
linear__list_teams() { printf '%s\n' '[{"id":"team-ops","key":"OPS","name":"Operations"}]'; }
linear__create_issue() {
  printf 'FILED team=%s\nFILED title=%s\nFILED body=%s\n' "$1" "$2" "$3" >&2
  printf '%s\n' '{"id":"issue-1","identifier":"OPS-999"}'
}
cd "$TEST_TMP"
export FORGE_REVIEW_IID=42 FORGE_PR_TOKEN=tok LINEAR_API_KEY=key
main
EOF
}

write_escaping_report() {
  mkdir -p "$TEST_TMP/.ops/test-reports/unit"
  cat > "$TEST_TMP/.ops/test-reports/unit/bats.xml" <<'XML'
<testsuites><testsuite name="test/b.bats"><testcase classname="test/b.bats" name="fails"><failure type="failure">boom</failure></testcase></testsuite></testsuites>
XML
}

@test "record-escapes: a recorded escape files the mapping-bug ticket on the manifest's team" {
  write_record
  write_escaping_report
  run_main_with_stubbed_forge_and_linear
  assert_success
  assert_output --partial "FILED team=team-ops"
  assert_output --partial "FILED title=Would-be escape: test/b.bats on !42"
  assert_output --partial "FILED body=The full suite failed on tests review !42's selection would not have run:"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "Selection context: areas lib.structs, reason \`impacted_areas\`, pipeline 9, commit abc."
  assert_output --partial "Filed OPS-999 for the mapping bug."
  refute_output --partial "not found; escape comment posted, no ticket filed"
}

# The full-suite reports the branch beneath a stacked review left: a
# directory in the jobs' layout, with the named files failing in the unit
# suite, or no failures when none are named.
write_target_reports() {
  local dir="$TEST_TMP/target/.ops/test-reports"
  mkdir -p "$dir/unit"
  {
    printf '<testsuites>'
    local file
    for file in "$@"; do
      printf '<testsuite name="%s"><testcase classname="%s" name="fails"><failure type="failure">boom</failure></testcase></testsuite>' "$file" "$file"
    done
    printf '</testsuites>\n'
  } > "$dir/unit/report.xml"
  printf '%s\n' "$dir"
}

@test "record-escapes: a stacked review's failure already failing on the branch beneath is not its escape" {
  write_record
  write_escaping_report
  REVIEW_TARGET=feat/lower-layer \
    TARGET_REPORTS="$(write_target_reports test/b.bats)" \
    run_main_with_stubbed_forge
  assert_success
  assert_output --partial "TARGET REPORTS read for feat/lower-layer"
  assert_output --partial "Review 42 targets 'feat/lower-layer': failures already failing there are that branch's review's, not this one's."
  assert_output --partial "No would-be escapes."
  refute_output --partial "Would-be escape"
  assert_equal "$(json_of "$(record_verdict)")" '[]'
}

@test "record-escapes: a stacked review's own failure is still an escape, and the comment says whose it is" {
  write_record
  write_escaping_report
  REVIEW_TARGET=feat/lower-layer \
    TARGET_REPORTS="$(write_target_reports)" \
    run_main_with_stubbed_forge
  assert_success
  assert_output --partial "SYNCED: ## Would-be escape"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "This review targets \`feat/lower-layer\`; failures already failing on that branch are left to its own review"
  assert_output --partial "Recorded 1 would-be escape(s)"
}

@test "record-escapes: a stacked review whose branch beneath has no reports carries no verdict" {
  write_record
  write_escaping_report
  REVIEW_TARGET=feat/lower-layer run_main_with_stubbed_forge
  assert_failure
  assert_output --partial "SYNCED: ## No escape verdict"
  assert_output --partial "the branch this review targets, 'feat/lower-layer', has no finished full-suite reports to judge against"
  refute_output --partial "Would-be escape"
}

@test "record-escapes: a review targeting the default branch reads no other branch's reports" {
  write_record
  write_escaping_report
  run_main_with_stubbed_forge
  assert_success
  refute_output --partial "TARGET REPORTS read"
  refute_output --partial "This review targets"
}

# The landed mode: the review is the one the commit at HEAD names, its
# record is collected from its pipeline, and the check reads this
# pipeline's reports. The commit message, the reference reader and the
# collection are stubbed; the collection copies the record staged under
# $TEST_TMP/archive into the metrics directory when one is staged, and
# fails otherwise, as the real one does when the pipeline holds none.
run_main_landed() {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    TEST_TMP="$TEST_TMP" \
    COMMIT_MESSAGE="${COMMIT_MESSAGE:-See merge request ksoft/tool!42}" \
    REVIEW_TARGET="${REVIEW_TARGET:-main}" \
    bash -uo pipefail <<'EOF'
export PROJ="$SHELLOPS_DIR"
unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
source "$SHELLOPS_DIR/actions/testing/record-escapes" > /dev/null 2>&1
forge__list_review_comments() { @arr __forge__list_review_comments__out; println "$__forge__list_review_comments__out"; }
forge__sync_managed_comment() { printf 'SYNCED: %s\n' "$4" >&2; printf '7\n'; }
forge__get_review() { @obj __forge__get_review__out '.base' "$REVIEW_TARGET"; println "$__forge__get_review__out"; }
forge__default_branch() { printf 'main\n'; }
forge__code_review_refs() { printf '%s\n' "$1" | grep -oE '![0-9]+' | tr -d '!' || true; }
git__commit_message() { printf '%s\n' "$COMMIT_MESSAGE"; }
target_reports() { printf 'TARGET REPORTS read for %s\n' "$2" >&2; return 1; }
testing__metrics__collect_review() {
  printf 'COLLECT review=%s\n' "$2" >&2
  [ -d "$TEST_TMP/archive" ] || return 1
  mkdir -p "$TESTING_METRICS_DIR"
  cp "$TEST_TMP"/archive/*.json "$TESTING_METRICS_DIR/"
  printf '1\n'
}
linear__list_teams() { printf '%s\n' '[{"id":"team-ops","key":"OPS","name":"Operations"}]'; }
linear__create_issue() {
  printf 'FILED title=%s\nFILED body=%s\n' "$2" "$3" >&2
  printf '%s\n' '{"id":"issue-1","identifier":"OPS-999"}'
}
cd "$TEST_TMP"
export FORGE_PR_TOKEN=tok LINEAR_API_KEY=key
main --landed
EOF
}

# The landed review's record, as its pipeline's archive holds it: a
# narrowed run that names review 42.
stage_landed_record() {
  mkdir -p "$TEST_TMP/archive"
  echo '{"run":{"id":"1","started_at":"2026-01-01T00:00:00Z","duration_seconds":5,"status":"passed","dispatch":true,"review":"42","pipeline":"9","commit":"abc"},"selection":{"mode":"selected","areas":["lib.structs"],"reason":"impacted_areas","selected":1,"total":2},"suites":[{"suite":"unit","runner":"bats","selected":1,"total":2,"duration_seconds":5,"status":"passed","escape_key":"file-path","tests":["test/a.bats"]}]}' \
    > "$TEST_TMP/archive/20260101T000000Z-1.json"
}

@test "record-escapes --landed: a commit naming no review is a skip" {
  COMMIT_MESSAGE="chore: release 1.2.3" run_main_landed
  assert_success
  assert_output --partial "No code review context, skipping."
  refute_output --partial "COLLECT"
}

@test "record-escapes --landed: the landed review's record is collected, and a clean full suite is a clean verdict on it" {
  stage_landed_record
  mkdir -p "$TEST_TMP/.ops/test-reports/unit"
  echo '<testsuites></testsuites>' > "$TEST_TMP/.ops/test-reports/unit/bats.xml"
  run_main_landed
  assert_success
  assert_output --partial "COLLECT review=42"
  assert_output --partial "No escapes."
  refute_output --partial "would-be"
  assert_equal "$(json_of "$(record_verdict)")" '[]'
}

@test "record-escapes --landed: a failure the landed selection did not run is an escape, on the review and its ticket" {
  stage_landed_record
  write_escaping_report
  run_main_landed
  assert_success
  assert_output --partial "SYNCED: ## Escape"
  assert_output --partial "The full suite on the default branch failed on tests this review's selection (areas: lib.structs) did not run:"
  assert_output --partial "- \`test/b.bats\`"
  assert_output --partial "a mapping bug that reached the default branch"
  assert_output --partial "FILED title=Escape: test/b.bats on !42"
  assert_output --partial "FILED body=The full suite on the default branch failed on tests review !42's selection did not run:"
  assert_output --partial "Recorded 1 escape(s) on review 42."
  refute_output --partial "Would-be"
  assert_equal "$(json_of "$(record_verdict)")" '["test/b.bats"]'
}

@test "record-escapes --landed: a landed review is judged on the branch it landed on, never against another branch's reports" {
  stage_landed_record
  write_escaping_report
  REVIEW_TARGET=feat/lower-layer run_main_landed
  assert_success
  refute_output --partial "TARGET REPORTS read"
  refute_output --partial "This review targets"
  assert_output --partial "Recorded 1 escape(s)"
}

@test "record-escapes --landed: a record that cannot be collected leaves no verdict, and the comment names the review" {
  run_main_landed
  assert_failure
  assert_output --partial "COLLECT review=42"
  assert_output --partial "SYNCED: ## No escape verdict"
  assert_output --partial "no record of review !42's selection could be collected from its pipeline"
  assert_output --partial "retry \`shellops/testing/escapes\`"
}

@test "record-escapes: an unknown option is a failure that shows the usage" {
  run env \
    SHELLOPS_DIR="$SHELLOPS_DIR" \
    TESTING_METRICS_DIR="$TESTING_METRICS_DIR" \
    "$SHELLOPS_DIR/actions/testing/record-escapes" --trunk
  assert_failure
  assert_output --partial "Unknown option: --trunk"
  assert_output --partial "Usage: action testing record-escapes"
}
