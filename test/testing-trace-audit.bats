#!/usr/bin/env bats

# The trace audit (lib/testing/trace/audit.sh): every file a test was traced
# reading, checked against what the static selection runs for a change to
# it. The cases run over the map and areas fixtures beside the module.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/trace/audit.sh"

  MAP="$(cat "$SHELLOPS_DIR/lib/testing/trace/map.fixture.json")"
  AREAS="$(cat "$SHELLOPS_DIR/lib/testing/trace/areas.fixture.json")"
}

# The finding for one file, and nothing when the audit has none for it.
finding_for() {
  @filter __finding_for__found "$(testing__trace__audit "$MAP" "$AREAS")" silt__text_is .file "$1"
  if @empty "$__finding_for__found"; then
    return 0
  fi
  json_at "$__finding_for__found" '.[0]'
}

# A map with one suite: alpha.bats stays on loopback and starts bash,
# beta.bats connects out and starts curl, gamma.bats starts docker.
REACHING_MAP='{"commit":"9fa43442","recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{"unit":{"runner":"bats","tests":{"test/alpha.bats":{"commit":"9fa43442","status":"passed","reads":[],"probes":[],"execs":["bash"],"connects":["127.0.0.1","::1"]},"test/beta.bats":{"commit":"9fa43442","status":"passed","reads":[],"probes":[],"execs":["bash","curl"],"connects":["93.184.216.34"]},"test/gamma.bats":{"commit":"9fa43442","status":"passed","reads":[],"probes":[],"execs":["docker"],"connects":[]}}}}}'

@test "reach: a test that connected past loopback or started a reaching program names its suite; loopback and a plain program do not" {
  run testing__trace__reach "$REACHING_MAP" '{"unit":{"runner":"bats"}}'
  assert_success
  assert_struct '[{"suite":"unit","tests":[{"test":"test/beta.bats","connects":["93.184.216.34"],"execs":["curl"]},{"test":"test/gamma.bats","connects":[],"execs":["docker"]}]}]'
}

@test "reach: a suite marked out_of_tree is what it says and is not reported" {
  run testing__trace__reach "$REACHING_MAP" '{"unit":{"runner":"bats","reach":"out_of_tree"}}'
  assert_success
  assert_struct '[]'
}

@test "audit: a read the file's area selects the test for is answered" {
  # lib/alpha/a.sh is read by test/alpha.bats, which lib.alpha lists.
  run finding_for lib/alpha/a.sh
  assert_struct '{"file":"lib/alpha/a.sh","area":"lib.alpha","tests":["test/beta.bats"]}'
}

@test "audit: a read by a test the file's area does not list is a finding naming the area" {
  run finding_for .envrc
  assert_struct '{"file":".envrc","area":"repo.envrc","tests":["test/alpha.bats"]}'
}

@test "audit: a read of a file under an inert area is a finding, since the area selects nothing" {
  run finding_for docs/guide.md
  assert_struct '{"file":"docs/guide.md","area":"docs","tests":["test/beta.bats"]}'
}

@test "audit: a full-suite area answers for every read under it" {
  run finding_for lib/core/c.sh
  assert_output ""
}

@test "audit: an untested area widens the run, so it answers for its reads" {
  run finding_for lib/gamma/g.sh
  assert_output ""
}

@test "audit: a file no area covers is mapping drift, which widens the run" {
  run finding_for test/helpers/setup.bash
  assert_output ""
}

@test "audit: a test file read by another test resolves through the areas that list it" {
  run finding_for test/beta.bats
  assert_struct '{"file":"test/beta.bats","area":"lib.beta","tests":["test/alpha.bats"]}'
}

@test "audit: findings are grouped by file and sorted" {
  run testing__trace__audit "$MAP" "$AREAS"
  assert_success
  assert_equal "$(plucked "$output" .file)" '[".envrc","docs/guide.md","lib/alpha/a.sh","test/beta.bats"]'
}

@test "audit: a map with no suites has no findings" {
  run testing__trace__audit '{"commit":null,"recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}' "$AREAS"
  assert_struct '[]'
}
