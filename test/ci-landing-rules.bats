#!/usr/bin/env bats
# Covers the landing mark in the pipeline rules (ADR.6@global): the full
# validation runs on a merge-request pipeline only when the scheduler has
# marked the merge request scheduler/next-merge, an unmarked pipeline runs governance
# alone and stays blocked, the marked one routes to the landing pool, and
# nothing reads the approval variable this forge never sets.

setup() {
  load helpers/json_setup.bash
  RULES="$SHELLOPS_DIR/.gitlab-ci/presets/rules.yml"
  # shellcheck disable=SC2016  # the $-expressions are GitLab's, matched as text
  MARK='$CI_MERGE_REQUEST_LABELS =~ /(^|,)scheduler\/next-merge(,|$)/'
}

# The `if:` lines of one rules preset, by name.
preset_ifs() {
  sed -n "/^\\.$1:/,/^\\.rules--[a-z-]*:/p" "$RULES" | grep -- '- if:'
}

# The merge-request arm of one rules preset.
preset_merge_request_arm() {
  preset_ifs "$1" | grep 'merge_request_event'
}

# The job files a stage includes, as paths under .gitlab-ci.
stage_job_files() {
  grep -ho 'jobs/[a-z-]*\.yml' "$SHELLOPS_DIR/.gitlab-ci/stages/$1.yml"
}

@test "rules--check: a merge-request pipeline runs the checks only under the landing mark" {
  run preset_merge_request_arm rules--check
  assert_success
  assert_output --partial "$MARK"
}

@test "rules--mr: a merge-request pipeline runs governance marked or not" {
  run preset_merge_request_arm rules--mr
  assert_success
  refute_output --partial 'CI_MERGE_REQUEST_LABELS'
}

@test "rules--landing: a landing-only job runs under the mark and nowhere else" {
  run preset_ifs rules--landing
  assert_success
  assert_output --partial "$MARK"
  refute_output --partial '"push"'
  refute_output --partial '"web"'
}

@test "rules--awaiting: an unmarked pipeline is held by a manual job that may not fail" {
  run sed -n '/^\.rules--awaiting:/,/^\.rules--[a-z-]*:/p' "$RULES"
  assert_success
  # shellcheck disable=SC2016  # the $-expressions are GitLab's, matched as text
  assert_output --partial '$CI_MERGE_REQUEST_LABELS !~ /(^|,)scheduler\/next-merge(,|$)/'
  assert_output --partial 'when: manual'
  assert_output --partial 'allow_failure: false'
}

@test "awaits-landing: the governance stage includes the hold and it takes the awaiting preset" {
  run grep -c 'govern--awaits-landing.yml' "$SHELLOPS_DIR/.gitlab-ci/stages/governance.yml"
  assert_output "1"
  run grep -c -- '- .rules--awaiting' "$SHELLOPS_DIR/.gitlab-ci/jobs/govern--awaits-landing.yml"
  assert_output "1"
}

@test "root workflow: a marked merge request routes to the landing pool" {
  run grep -A 4 -F "$MARK" "$SHELLOPS_DIR/.gitlab-ci.yml"
  assert_success
  assert_output --partial 'SHELLOPS_RUNNER_POOL: landing'
}

@test "validation and profile: no merge-request job there runs outside the landing run" {
  for file in $(stage_job_files validation) $(stage_job_files profile); do
    run grep -c -- '- .rules--mr' "$SHELLOPS_DIR/.gitlab-ci/$file"
    assert_output "0"
  done
}

@test "testing/escapes: runs on a marked pipeline alone" {
  run grep -F "$MARK" "$SHELLOPS_DIR/.gitlab-ci/jobs/testing--escapes.yml"
  assert_success
}

@test "nothing under .gitlab-ci reads the approval variable" {
  run grep -r 'CI_MERGE_REQUEST_APPROVED' "$SHELLOPS_DIR/.gitlab-ci" "$SHELLOPS_DIR/.gitlab-ci.yml"
  assert_failure
  assert_output ""
}
