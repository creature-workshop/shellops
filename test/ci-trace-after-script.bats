#!/usr/bin/env bats
# Covers the trace job's after_script. The runner starts a new container for
# the after_script of a script it cut off, and the before_script does not run
# there, so the after_script installs git before the first command that loads
# .envrc, installs the rest, and signs in before it pushes.
# The patterns below name the literal variables the YAML carries.
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

# The steps of the trace job's after_script, one per line, in order.
after_script_steps() {
  sed -n '/^  after_script:/,/^  [a-z_]*:/p' "$SHELLOPS_DIR/.gitlab-ci/jobs/testing--trace.yml" \
    | grep '^    - ' \
    | sed 's/^    - //'
}

@test "ci trace after_script: installs git, trusts the checkout and signs in before it pushes the notes" {
  run after_script_steps
  assert_success
  assert_line --index 0 '!reference [.git-present, before_script]'
  assert_line --index 1 './cli/install jq git ca-certificates'
  assert_line --index 2 'git config --global --add safe.directory "$CI_PROJECT_DIR"'
  assert_line --index 3 './action git auth "blizz" "$FORGE_ADMIN_TOKEN"'
  assert_line --index 4 './action git config "Blizz" "blizz@kernelle-soft.com"'
  assert_line --index 5 'cli/push-trace-notes'
  [ "${#lines[@]}" -eq 6 ]
}

@test "ci trace after_script: has time to install before the runner stops it" {
  run grep -c '^    RUNNER_AFTER_SCRIPT_TIMEOUT: 5m$' "$SHELLOPS_DIR/.gitlab-ci/jobs/testing--trace.yml"
  assert_success
  assert_output "1"
}
