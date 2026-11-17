#!/usr/bin/env bats

# The profiling declaration: read through the config module, checked against
# its schema and the profilers the kind knows, and read back by profiler,
# command and measure.

setup() {
  load helpers/setup.bash

  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"

  import "$SHELLOPS_DIR/lib/profile/api.sh"
}

teardown() {
  rm -rf "$TEST_PROJ"
}

write_profiling_yaml() {
  mkdir -p "$TEST_PROJ/.ops/config"
  printf 'forks:\n  test plan:\n    forks: 6000\n    starts: 1500\n  lint:\n    forks: 17500\n    starts: 2700\n' > "$TEST_PROJ/.ops/config/profiling.yaml"
}

@test "profile__declaration: an empty object when the repository declares nothing" {
  run profile__declaration
  assert_success
  assert_struct "{}"
}

@test "profile__declaration: reads .ops/config/profiling.yaml as a struct" {
  write_profiling_yaml
  run profile__declaration
  assert_success
  @get starts "$output" '.forks.lint.starts'
  assert_equal "$starts" 2700
  @get forks "$output" '.forks."test plan".forks'
  assert_equal "$forks" 6000
}

@test "profile__declaration: takes a root in place of PROJ" {
  write_profiling_yaml
  PROJ=/elsewhere run profile__declaration "$TEST_PROJ"
  assert_success
  @get forks "$output" '.forks.lint.forks'
  assert_equal "$forks" 17500
}

@test "profile__declaration: a ceiling that is not an integer breaks the schema and says why" {
  mkdir -p "$TEST_PROJ/.ops/config"
  printf 'forks:\n  lint:\n    forks: many\n' > "$TEST_PROJ/.ops/config/profiling.yaml"
  run profile__declaration
  assert_failure
  assert_output --partial "forks"
}

@test "profile__declaration: a profiler the kind does not know fails, naming the ones it does" {
  mkdir -p "$TEST_PROJ/.ops/config"
  printf 'nope:\n  lint:\n    forks: 1\n' > "$TEST_PROJ/.ops/config/profiling.yaml"
  run profile__declaration
  assert_failure
  assert_output --partial "names no profiler 'nope'"
  assert_output --partial "forks"
}

@test "profile__declared_profilers / profile__declared_commands: the profilers, and each one's commands sorted by name" {
  write_profiling_yaml
  __decl="$(profile__declaration)"
  run profile__declared_profilers "$__decl"
  assert_struct '["forks"]'
  run profile__declared_commands "$__decl" forks
  assert_struct '["lint","test plan"]'
  run profile__declared_commands "$__decl" nothing
  assert_struct '[]'
}

@test "profile__ceilings / profile__ceiling: a command's ceilings by measure, or nothing" {
  write_profiling_yaml
  __decl="$(profile__declaration)"
  run profile__ceilings "$__decl" forks lint
  assert_success
  @get forks "$output" '.forks'
  assert_equal "$forks" 17500
  @get starts "$output" '.starts'
  assert_equal "$starts" 2700
  run profile__ceiling "$__decl" forks lint starts
  assert_output 2700
  run profile__ceiling "$__decl" forks lint wall
  assert_output ""
  run profile__ceiling "$__decl" forks nothing starts
  assert_output ""
}

@test "the repository's own declaration reads, and names only measures the forks profiler reports" {
  run profile__declaration "$SHELLOPS_DIR"
  assert_success
  for __command in "test plan" "install --check" lint; do
    @keys keys "$(profile__ceilings "$output" forks "$__command")"
    assert_equal "$(json_of "$keys")" '["forks","starts"]'
  done
}
