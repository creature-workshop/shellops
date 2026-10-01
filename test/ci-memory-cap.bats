#!/usr/bin/env bats
# Covers the CI presets' memory cap: the hidden job every before_script under
# .gitlab-ci references first, so each CI job's commands run under the cap.
# The patterns below name the literal $SHELLOPS_DIR the YAML carries.
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

# The first step of every before_script under .gitlab-ci that is not the
# reference to the cap, sorted.
first_steps_without_cap() {
  grep -rh -A1 "^  before_script:" "$SHELLOPS_DIR/.gitlab-ci" \
    | grep -v -e "^--$" -e "before_script:" -e "memory-cap, before_script" \
    | sort
}

@test "ci memory cap: the hidden job applies the cap from the shellops checkout" {
  run grep -c '^    - \. "\$SHELLOPS_DIR/lib/stdout/api.sh" && \. "\$SHELLOPS_DIR/lib/process/memory_cap.sh" && process__memory_cap__apply$' "$SHELLOPS_DIR/.gitlab-ci/presets/shellops.yml"
  assert_success
  assert_output "1"
}

@test "ci memory cap: every before_script but the three fragments references it first" {
  run first_steps_without_cap
  assert_success
  assert_line --index 0 --partial 'lib/process/memory_cap.sh'
  assert_line --index 1 --partial './.scripts/git-present'
  assert_line --index 2 --partial 'setsid ./cli/stale-guard'
  [ "${#lines[@]}" -eq 3 ]
}

@test "ci memory cap: the fuzz preset turns the cap off, since AddressSanitizer reserves its shadow before the first input" {
  run grep -c '^    SHELLOPS_MEMORY_CAP_KB: unlimited$' "$SHELLOPS_DIR/.gitlab-ci/presets/fuzz.yml"
  assert_success
  assert_output "1"
}
