#!/usr/bin/env bats
# Covers the landing mark in the pipeline rules (ADR.6@global): the
# validation runs on a merge-request pipeline only when the scheduler has
# marked the merge request scheduler/next-merge, an unmarked pipeline runs governance
# alone and stays blocked, the marked one routes to the landing pool, the
# full suite and the escape check run on the trunk and never under the mark,
# and nothing reads the approval variable this forge never sets.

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

@test "rules--check: the default branch's push runs no check, and a person may still start one by hand" {
  run preset_ifs rules--check
  assert_success
  refute_output --partial '"push"'
  assert_output --partial '"web"'
}

@test "fuzz regressions: run where every check does, and on the fuzz automation's merge requests" {
  run grep -c -- '!reference \[.rules--check, rules\]' "$SHELLOPS_DIR/.gitlab-ci/jobs/fuzz-regression.yml"
  assert_output "3"
  run grep -c -- 'CI_PIPELINE_SOURCE == "push"' "$SHELLOPS_DIR/.gitlab-ci/jobs/fuzz-regression.yml"
  assert_output "0"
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

@test "sync-hat: governance runs it on every merge request, and hygiene waits for the lane label" {
  run grep -c 'agents--sync-hat.yml' "$SHELLOPS_DIR/.gitlab-ci/stages/governance.yml"
  assert_output "1"
  run grep -c -- './action agents sync-hat' "$SHELLOPS_DIR/.gitlab-ci/jobs/agents--sync-hat.yml"
  assert_output "1"
  run grep -c -- '- .rules--mr' "$SHELLOPS_DIR/.gitlab-ci/jobs/agents--sync-hat.yml"
  assert_output "1"
  run grep -c -- '- "shellops/agents/sync-hat"' "$SHELLOPS_DIR/.gitlab-ci/jobs/govern--code-review-hygiene.yml"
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

@test "rules--trunk: the full suite runs on the default branch and by hand, never on a merge request" {
  run preset_ifs rules--trunk
  assert_success
  # shellcheck disable=SC2016  # the $-expressions are GitLab's, matched as text
  assert_output --partial '$CI_PIPELINE_SOURCE == "push" && $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH'
  assert_output --partial '"web"'
  refute_output --partial "$MARK"
  run sed -n '/^\.rules--trunk:/,/^\.rules--[a-z-]*:/p' "$RULES"
  assert_output --partial 'merge_request_event"
      when: never'
}

@test "the full-suite jobs take the full-suite preset, which the phase binds" {
  for job in shell--test rust--test rust--coverage; do
    run grep -c -- '- .rules--full-suite' "$SHELLOPS_DIR/.gitlab-ci/jobs/$job.yml"
    assert_output "1"
  done
}

@test "phase.yml chooses the gating phase, and both contexts include it" {
  run grep -c 'local: /.gitlab-ci/testing/phases/gating.yml' "$SHELLOPS_DIR/.gitlab-ci/testing/phase.yml"
  assert_output "1"
  for context in code-review main-build; do
    run grep -c 'local: /.gitlab-ci/testing/phase.yml' "$SHELLOPS_DIR/.gitlab-ci/contexts/$context.yml"
    assert_output "1"
  done
}

@test "phases/gating: the full suite is bound to the trunk, and the check judges the landed review" {
  run grep -c 'extends: .rules--trunk' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/gating.yml"
  assert_output "1"
  run grep -c 'local: /.gitlab-ci/testing/phases/gating/escapes.yml' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/gating.yml"
  assert_output "1"
  run grep -F "$MARK" "$SHELLOPS_DIR/.gitlab-ci/testing/phases/gating/escapes.yml"
  assert_failure
  # shellcheck disable=SC2016  # the $-expressions are GitLab's, matched as text
  run grep -c -F '$CI_PIPELINE_SOURCE == "push" && $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/gating/escapes.yml"
  assert_output "1"
  run grep -c -- 'record-escapes --landed' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/gating/escapes.yml"
  assert_output "1"
}

@test "phases/shadow: the full suite is bound to every landing run, and the check runs under the mark" {
  run grep -c 'extends: .rules--check' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/shadow.yml"
  assert_output "1"
  run grep -c 'local: /.gitlab-ci/testing/phases/shadow/escapes.yml' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/shadow.yml"
  assert_output "1"
  run grep -F "$MARK" "$SHELLOPS_DIR/.gitlab-ci/testing/phases/shadow/escapes.yml"
  assert_success
  run grep -c -- '--landed' "$SHELLOPS_DIR/.gitlab-ci/testing/phases/shadow/escapes.yml"
  assert_output "0"
}

@test "no phase carries the escape check twice: the profile stage leaves it to the phase" {
  run grep -c 'testing--escapes' "$SHELLOPS_DIR/.gitlab-ci/stages/profile.yml"
  assert_output "0"
}

@test "nothing under .gitlab-ci reads the approval variable" {
  run grep -r 'CI_MERGE_REQUEST_APPROVED' "$SHELLOPS_DIR/.gitlab-ci" "$SHELLOPS_DIR/.gitlab-ci.yml"
  assert_failure
  assert_output ""
}

@test "govern/certify: a tag's pipeline runs the attempt, one at a time, and the trunk's push does not" {
  run stage_job_files publishing
  assert_output --partial "jobs/govern--certify.yml"
  # shellcheck disable=SC2016  # the $-expression is GitLab's, matched as text
  run grep -c -- 'if: \$CI_COMMIT_TAG' "$SHELLOPS_DIR/.gitlab-ci/jobs/govern--certify.yml"
  assert_output "1"
  run grep -c -- 'CI_PIPELINE_SOURCE == "push"' "$SHELLOPS_DIR/.gitlab-ci/jobs/govern--certify.yml"
  assert_output "0"
  run grep -c -- 'resource_group: certify' "$SHELLOPS_DIR/.gitlab-ci/jobs/govern--certify.yml"
  assert_output "1"
}
