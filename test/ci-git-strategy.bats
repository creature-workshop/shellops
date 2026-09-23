#!/usr/bin/env bats
# Covers the CI checkout strategy: every job clones into an empty directory,
# so no job fetches into a checkout a runner kept from an earlier job, where a
# stale shallow entry fails get_sources before any script runs.

setup() {
  load helpers/json_setup.bash
}

# Every GIT_STRATEGY value set anywhere under .gitlab-ci, one per line.
git_strategies() {
  grep -rhoE "^ +GIT_STRATEGY: *[a-z\"]+" "$SHELLOPS_DIR/.gitlab-ci" \
    | sed -E 's/^ +GIT_STRATEGY: *//; s/"//g' \
    | sort -u
}

@test "ci git strategy: the .shellops preset every job extends clones" {
  run sed -n '/^\.shellops:/,/^\.shellops-rust:/p' "$SHELLOPS_DIR/.gitlab-ci/presets/shellops.yml"
  assert_success
  assert_line '    GIT_STRATEGY: clone'
}

@test "ci git strategy: no job overrides the clone with a strategy that reuses a checkout" {
  run git_strategies
  assert_success
  assert_output "clone"
}
