#!/usr/bin/env bats
# Covers the main-build context's candidate job: the trunk runs no check of
# its own (ADR.3@global), so candidate names plan-version's dotenv in its
# needs and no linting or validation job, and no job of those stages is
# admitted on the default branch's push.

setup() {
  load helpers/json_setup.bash
  RULES="$SHELLOPS_DIR/.gitlab-ci/presets/rules.yml"
}

# The job files the linting and validation stages include, as paths under
# .gitlab-ci.
stage_job_files() {
  grep -ho 'jobs/[a-z-]*\.yml' \
    "$SHELLOPS_DIR/.gitlab-ci/stages/linting.yml" \
    "$SHELLOPS_DIR/.gitlab-ci/stages/validation.yml"
}

# The jobs candidate names in its needs.
candidate_needs() {
  sed -n '/^"shellops\/govern\/candidate":/,/^"shellops\/govern\/create-release":/p' \
    "$SHELLOPS_DIR/.gitlab-ci/contexts/main-build.yml" \
    | grep -o 'job: "shellops/[^"]*"' \
    | sed 's/^job: //' \
    | sort -u
}

@test "candidate needs: plan-version's dotenv, and no check, since the trunk runs none" {
  run candidate_needs
  assert_success
  assert_output '"shellops/govern/plan-version"'
}

@test "no linting or validation job runs on the default branch's push: each takes a preset, and no preset but main-build admits it" {
  for file in $(stage_job_files); do
    # shellcheck disable=SC2016  # the $-expression is GitLab's, matched as text
    run grep -c -- 'CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH' "$SHELLOPS_DIR/.gitlab-ci/$file"
    assert_output "0"
  done
  run sed -n '/^\.rules--check:/,/^\.rules--[a-z-]*:/p' "$RULES"
  refute_output --partial '"push"'
}
