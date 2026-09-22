#!/usr/bin/env bats
# Covers the main-build context's candidate job: it names every linting and
# validation job the main pipeline runs in its needs, since a job with needs
# waits on the jobs it names and on nothing else, and a check left out could
# go red with the record still cut (ADR 000025).

setup() {
  load helpers/json_setup.bash
}

# The job files the linting and validation stages include, as paths under
# .gitlab-ci.
stage_job_files() {
  grep -ho 'jobs/[a-z-]*\.yml' \
    "$SHELLOPS_DIR/.gitlab-ci/stages/linting.yml" \
    "$SHELLOPS_DIR/.gitlab-ci/stages/validation.yml"
}

# The names of the jobs those files define that run on the main pipeline: a
# file ruled for merge requests alone, marked or not, defines none of them.
main_stage_jobs() {
  for file in $(stage_job_files); do
    if ! grep -q 'rules--mr\|rules--landing' "$SHELLOPS_DIR/.gitlab-ci/$file"; then
      grep -o '^"shellops/[^"]*"' "$SHELLOPS_DIR/.gitlab-ci/$file"
    fi
  done | sort -u
}

# The jobs candidate names in its needs.
candidate_needs() {
  sed -n '/^"shellops\/govern\/candidate":/,/^"shellops\/govern\/create-release":/p' \
    "$SHELLOPS_DIR/.gitlab-ci/contexts/main-build.yml" \
    | grep -o 'job: "shellops/[^"]*"' \
    | sed 's/^job: //' \
    | sort -u
}

@test "candidate needs: every linting and validation job the main pipeline runs is named" {
  run comm -23 <(main_stage_jobs) <(candidate_needs)
  assert_success
  assert_output ""
}

@test "candidate needs: the three fuzz regressions are named, optional since they run on a push alone" {
  run sed -n '/^"shellops\/govern\/candidate":/,/^"shellops\/govern\/create-release":/p' "$SHELLOPS_DIR/.gitlab-ci/contexts/main-build.yml"
  assert_success
  assert_output --partial 'job: "shellops/lexer-regression"
      optional: true'
  assert_output --partial 'job: "shellops/parser-regression"
      optional: true'
  assert_output --partial 'job: "shellops/lowering-regression"
      optional: true'
}
