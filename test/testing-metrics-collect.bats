#!/usr/bin/env bats

# Collecting the merged reviews' records into the metrics directory
# (lib/testing/metrics/collect.sh), with the forge stubbed: the list of merged
# reviews, each review's pipeline, and the archive a job kept are all answered
# from what the test staged under $TEST_TMP.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/metrics/fixtures.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
  @arr REVIEWS
  @obj OPTIONS '.token' tok
  stub_forge
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

# The forge, answering from what the test staged: the merged reviews handed to
# it, a review's pipeline from $TEST_TMP/pipeline-<iid>.json, and a job's
# archive from the tree under $TEST_TMP/archive-<job>.
stub_forge() {
  forge__merged_reviews_since() { printf '%s\n' "$REVIEWS"; }
  forge__review_pipeline() {
    @get __stub_forge__review_number "$1" '.review_number'
    cat "$TEST_TMP/pipeline-$__stub_forge__review_number.json" 2>/dev/null
  }
  forge__unpack_job_artifacts() {
    [ -d "$TEST_TMP/archive-$2" ] || return 1
    cp -R "$TEST_TMP/archive-$2/." "$3/"
  }
}

# A review numbered $1, merged into main.
merge_review() {
  @arr __merge_review__no_labels
  @obj __merge_review__iid \
    '.iid' "$1" \
    '.merged_at' '2026-09-01T00:00:00Z' \
    '.labels' "$__merge_review__no_labels"
  @push REVIEWS "$REVIEWS" "$__merge_review__iid"
}

# Review $1's pipeline: an impacted job numbered $2 that kept an archive
# (unless $3 says false), an escapes job numbered $4 that kept one when $4 is
# given, beside a full-suite job that kept one.
stage_pipeline() {
  local jobs
  @true __stage_pipeline__yes
  @obj __stage_pipeline__id '.id' "$2" '.name' 'shellops/testing/impacted' '.status' SUCCESS '.archive' "${3:-$__stage_pipeline__yes}"
  @true __stage_pipeline__archive
  @obj __stage_pipeline__first '.id' 1 '.name' 'shellops/shell/test' '.status' SUCCESS '.archive' "$__stage_pipeline__archive"
  @arr jobs \
    "$__stage_pipeline__id" \
    "$__stage_pipeline__first"
  if [ -n "${4:-}" ]; then
    @true __stage_pipeline__archive
    @obj __stage_pipeline__id '.id' "$4" '.name' 'shellops/testing/escapes' '.status' SUCCESS '.archive' "$__stage_pipeline__archive"
    @push jobs "$jobs" "$__stage_pipeline__id"
  fi
  @obj __stage_pipeline__pipeline '.id' 7 '.status' SUCCESS
  @obj __stage_pipeline__out \
    '.iid' "$1" \
    '.base' main \
    '.pipeline' "$__stage_pipeline__pipeline" \
    '.jobs' "$jobs"
  println "$__stage_pipeline__out" > "$TEST_TMP/pipeline-$1.json"
}

# Review $1's pipeline when its impacted job ran as two shards, numbered $2
# and $3, each of which kept an archive, beside a full-suite job.
stage_sharded_pipeline() {
  local jobs
  @true __stage_sharded_pipeline__archive
  @obj __stage_sharded_pipeline__id '.id' "$2" '.name' 'shellops/testing/impacted 1/2' '.status' SUCCESS '.archive' "$__stage_sharded_pipeline__archive"
  @obj __stage_sharded_pipeline__first '.id' "$3" '.name' 'shellops/testing/impacted 2/2' '.status' SUCCESS '.archive' "$__stage_sharded_pipeline__archive"
  @obj __stage_sharded_pipeline__second '.id' 1 '.name' 'shellops/shell/test 1/2' '.status' SUCCESS '.archive' "$__stage_sharded_pipeline__archive"
  @arr jobs \
    "$__stage_sharded_pipeline__id" \
    "$__stage_sharded_pipeline__first" \
    "$__stage_sharded_pipeline__second"
  @obj __stage_sharded_pipeline__pipeline '.id' 7 '.status' SUCCESS
  @obj __stage_sharded_pipeline__out \
    '.iid' "$1" \
    '.base' main \
    '.pipeline' "$__stage_sharded_pipeline__pipeline" \
    '.jobs' "$jobs"
  println "$__stage_sharded_pipeline__out" > "$TEST_TMP/pipeline-$1.json"
}

# Job $1's archive, holding the record of run $1 where the job wrote it.
stage_archive() {
  testing__metrics__fixture_staged_record \
    "$TEST_TMP/archive-$1/.ops/testing-metrics" \
    "$1" selected impacted_areas 3 10 40
}

# Whether the record of run $1 sits in the metrics directory.
collected() {
  [ -f "$TESTING_METRICS_DIR/20260816T120000Z-$1.json" ]
}

collect() {
  testing__metrics__collect "$OPTIONS" 2026-08-15T00:00:00Z main
}

tally() {
  json_of "$output"
}

@test "testing__metrics__collect: copies each merged review's record into the metrics directory and tallies them" {
  merge_review 12
  stage_pipeline 12 201
  stage_archive 201
  merge_review 13
  stage_pipeline 13 202
  stage_archive 202

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":2,"records":2,"held":0,"skipped":0}'
  assert collected 201
  assert collected 202
  assert_equal "$(count_at "$(testing__metrics__records)")" 2
}

@test "testing__metrics__collect: records already in the directory stay beside the collected ones" {
  testing__metrics__fixture_staged_record "$TESTING_METRICS_DIR" own selected impacted_areas 1 10 20
  merge_review 12
  stage_pipeline 12 201
  stage_archive 201

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":1,"held":0,"skipped":0}'
  assert_equal "$(count_at "$(testing__metrics__records)")" 2
}

@test "testing__metrics__collect: a review whose pipeline cannot be read is skipped, counted and named" {
  merge_review 12
  stage_pipeline 12 201
  stage_archive 201
  merge_review 14

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":2,"records":1,"held":0,"skipped":1}'
  assert_equal "$(grep -c 'no record read from review 14: its pipeline cannot be read' <<< "$stderr")" 1
}

@test "testing__metrics__collect: a review's record is read from its escapes job's archive, where the verdict is" {
  merge_review 12
  @true yes
  stage_pipeline 12 201 "$yes" 301
  stage_archive 201
  stage_archive 301
  @arr empty
  testing__metrics__fixture_verdict "$TEST_TMP/archive-301/.ops/testing-metrics" 301 "$empty"

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":1,"held":0,"skipped":0}'
  assert collected 301
  refute collected 201
  assert_equal "$(plucked "$(testing__metrics__records)" .escapes)" '[[]]'
}

@test "testing__metrics__collect: a review whose escapes job kept no archive is read from its impacted job's" {
  merge_review 12
  stage_pipeline 12 201
  stage_archive 201

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":1,"held":0,"skipped":0}'
  assert collected 201
  records="$(testing__metrics__records)"
  assert_equal "$(count_at "$records")" 1
  assert_equal "$(has_member "$records" '.[0]' escapes)" false
}

@test "testing__metrics__collect: a review no job of which kept an archive of the records is skipped" {
  merge_review 12
  @false no
  stage_pipeline 12 201 "$no"
  stage_archive 201

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":0,"held":0,"skipped":1}'
  assert_equal "$(grep -c 'no record read from review 12: no testing/escapes or testing/impacted job' <<< "$stderr")" 1
}

@test "testing__metrics__collect: an archive that cannot be read is skipped" {
  merge_review 12
  stage_pipeline 12 201

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":0,"held":0,"skipped":1}'
  assert_equal "$(grep -c 'no record read from review 12: the archive of job 201 cannot be read' <<< "$stderr")" 1
}

@test "testing__metrics__collect: an archive holding no record is skipped" {
  merge_review 12
  stage_pipeline 12 201
  mkdir -p "$TEST_TMP/archive-201/.ops/test-reports"

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":0,"held":0,"skipped":1}'
  assert_equal "$(grep -c 'no record read from review 12: the archive of job 201 holds no record' <<< "$stderr")" 1
}

# A record of review $1 already in the metrics directory, as an earlier
# pipeline's collection left it.
hold_review() {
  testing__metrics__fixture_staged_record "$TESTING_METRICS_DIR" "held-$1" selected impacted_areas 3 10 40
  @encode_string __hold_review__review "$1"
  json_file_with "$TESTING_METRICS_DIR/20260816T120000Z-held-$1.json" "$TESTING_METRICS_DIR/20260816T120000Z-held-$1.json" \
    .run.review "$__hold_review__review"
}

@test "testing__metrics__collect: a review whose record the directory already holds is counted as held and not read again" {
  hold_review 12
  merge_review 12
  stage_pipeline 12 201
  stage_archive 201
  merge_review 13
  stage_pipeline 13 202
  stage_archive 202

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":2,"records":1,"held":1,"skipped":0}'
  refute collected 201
  assert collected 202
  assert_equal "$(count_at "$(testing__metrics__records)")" 2
}

@test "testing__metrics__collect: a held record naming no review holds nothing" {
  testing__metrics__fixture_staged_record "$TESTING_METRICS_DIR" own selected impacted_areas 1 10 20
  merge_review 12
  stage_pipeline 12 201
  stage_archive 201

  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":1,"records":1,"held":0,"skipped":0}'
  assert collected 201
}

@test "testing__metrics__collect: no merged reviews is an empty tally" {
  run --separate-stderr collect
  assert_success
  assert_equal "$(json_of "$(tally)")" '{"reviews":0,"records":0,"held":0,"skipped":0}'
}

@test "testing__metrics__collect: the merged-review list failing to load is a failure" {
  forge__merged_reviews_since() { return 1; }

  run --separate-stderr collect
  assert_failure
}

# One review on its own, as the escape check on the trunk reads the review
# that landed.
collect_review() {
  @set __collect_review__with_review_number "$OPTIONS" '.review_number' "$1"
  testing__metrics__collect_review "$__collect_review__with_review_number" "$1"
}

@test "testing__metrics__collect_review: copies one review's record into the metrics directory and prints how many" {
  stage_pipeline 12 201
  stage_archive 201

  run --separate-stderr collect_review 12
  assert_success
  assert_output "1"
  assert collected 201
}

@test "testing__metrics__collect_review: reads the escapes job's copy, where the verdict is, over the impacted job's" {
  @true yes
  stage_pipeline 12 201 "$yes" 301
  stage_archive 201
  stage_archive 301
  @arr empty
  testing__metrics__fixture_verdict "$TEST_TMP/archive-301/.ops/testing-metrics" 301 "$empty"

  run --separate-stderr collect_review 12
  assert_success
  assert collected 301
  refute collected 201
}

@test "testing__metrics__collect_review: a sharded run's records are read from every shard's archive" {
  stage_sharded_pipeline 540 61 62
  stage_archive 61
  stage_archive 62
  @obj options '.token' tok '.review_number' 540

  run testing__metrics__collect_review "$options" 540
  assert_success
  assert_output "2"
  collected 61
  collected 62
}

@test "testing__metrics__collect_review: a sharded run with one shard's archive unreadable is a failure that says so" {
  stage_sharded_pipeline 541 63 64
  stage_archive 63
  @obj options '.token' tok '.review_number' 541

  run testing__metrics__collect_review "$options" 541
  assert_failure
  assert_output --partial "cannot be read"
  ! collected 63
}

@test "testing__metrics__collect_review: a review whose pipeline cannot be read is a failure that says so" {
  run --separate-stderr collect_review 14
  assert_failure
  assert_output ""
  assert_equal "$(grep -c 'no record read from review 14: its pipeline cannot be read' <<< "$stderr")" 1
}

@test "testing__metrics__collect_review: an archive holding no record is a failure that says so" {
  stage_pipeline 12 201
  mkdir -p "$TEST_TMP/archive-201/.ops/test-reports"

  run --separate-stderr collect_review 12
  assert_failure
  assert_equal "$(grep -c 'no record read from review 12: the archive of job 201 holds no record' <<< "$stderr")" 1
}
