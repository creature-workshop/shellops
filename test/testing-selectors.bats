#!/usr/bin/env bats

# Selectors (lib/testing/selectors/api.sh): the kind, its confidence set, the
# answers every registered selector gives for a change, how the answers
# compose, and the area map as the one selector the module ships
# (areas.selector.op.sh).

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/selectors/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
  return 0
}

# Copies the named fixture plugins into a root of their own.
plugin_root() {
  mkdir -p "$TEST_TMP/selectors"
  for name in "$@"; do
    cp "$TEST_DIR/fixtures/selectors/$name.selector.op.sh" "$TEST_TMP/selectors/"
  done
  printf '%s\n' "$TEST_TMP/selectors"
}

# A selector defined in the shell: advisory, selecting test/z.bats and
# claiming nothing.
load_inline_selector() {
  @selector.inline() {
    @confidence() { printf 'advisory\n'; }
    @select() { @obj '.tests' "$(@obj '.unit' "$(@arr test/z.bats)")" '.claimed' "$(@arr)" '.unclaimed' "$1"; }
  }
  testing__selectors__load inline
}

# A stub runner for the area selector's suites config.
sss_run_selected() { :; }
sss_run_all() { :; }
sss_suite_schema() { printf '%s' '{"type":"object","required":["runner"],"properties":{"runner":{"const":"sss"},"root":{"type":"string"},"glob":{"type":"string"},"discovery":{"type":"array","items":{"type":"string"}}},"additionalProperties":false}'; }
sss_suite_defaults() { echo '{}'; }
sss_strategies() { echo '["filename"]'; }

# A project with two mapped areas, one of which loads the other, and a file
# no area covers.
make_proj() {
  setup_proj
  mkdir -p "$TEST_PROJ/lib/alpha" "$TEST_PROJ/lib/beta" "$TEST_PROJ/test"
  # The load is a plain path, which the scanner places under the project.
  printf '. lib/beta/b.sh\n' > "$TEST_PROJ/lib/alpha/a.sh"
  printf 'x\n' > "$TEST_PROJ/lib/beta/b.sh"
  touch "$TEST_PROJ/test/a.bats" "$TEST_PROJ/test/b.bats" "$TEST_PROJ/stray.sh"
  AREAS='{"alpha":{"paths":["lib/alpha"],"tests":{"unit":["test/a.bats"]},"inert":false,"full_suite":false},"beta":{"paths":["lib/beta"],"tests":{"unit":["test/b.bats"]},"inert":false,"full_suite":false}}'
  SUITES="$(testing_effective_suites '{"unit":{"runner":"sss","root":"test","glob":"*.bats"}}')"
}

@test "selectors: importing the module loads the area selector, a prior, and the trace selector, a ground truth" {
  run testing__selectors__names
  assert_output '["areas","trace"]'

  run testing__selectors__confidence areas
  assert_output prior
}

@test "CONFIDENCE: the three words, and nothing else" {
  run @enum_values testing__selectors__CONFIDENCE
  assert_output '["ground_truth","prior","advisory"]'
  assert_equal "$testing__selectors__CONFIDENCE_GROUND_TRUTH" ground_truth
  assert_equal "$testing__selectors__CONFIDENCE_ADVISORY" advisory
}

@test "load_all: a plugin under a copied-in root loads and registers under its filename's id" {
  testing__selectors__load_all "$(plugin_root demo)"
  run testing__selectors__names
  assert_output '["areas","trace","demo"]'

  run testing__selectors__confidence demo
  assert_output prior

  run testing__selectors__select demo '["lib/x.sh"]' '{}'
  assert_equal "$(jq -c . <<< "$output")" '{"tests":{},"claimed":[],"unclaimed":["lib/x.sh"]}'
}

@test "load_all: a selector whose confidence is no word of the set is refused, naming the word" {
  run testing__selectors__load_all "$(plugin_root untrusted)"
  assert_failure
  assert_output --partial "selector 'untrusted' answers confidence 'guesswork', not one of ground_truth, prior, advisory"
}

@test "load: a plugin defined in the shell loads once, and a missing role is refused" {
  load_inline_selector
  load_inline_selector
  run testing__selectors__names
  assert_output '["areas","trace","inline"]'

  @selector.gappy() {
    @confidence() { printf 'prior\n'; }
  }
  run testing__selectors__load gappy
  assert_failure
  assert_output --partial "missing required role(s): select"
}

@test "selections: every registered selector's answer, with its id and confidence, in load order" {
  testing__selectors__load_all "$(plugin_root demo)"
  load_inline_selector
  make_proj

  run --separate-stderr testing__selectors__selections '["lib/alpha/a.sh","stray.sh"]' "$(@obj '.names' "$(@arr alpha)" '.added' "$(@arr)" '.areas' "$AREAS" '.suites' "$SUITES")"
  assert_success
  assert_equal "$(jq -c 'map(.id)' <<< "$output")" '["areas","trace","demo","inline"]'
  assert_equal "$(jq -c 'map(.confidence)' <<< "$output")" '["prior","ground_truth","prior","advisory"]'
  assert_equal "$(jq -c '.[0].claimed' <<< "$output")" '["lib/alpha/a.sh"]'
  assert_equal "$(jq -c '.[3].tests' <<< "$output")" '{"unit":["test/z.bats"]}'
}

@test "selections: a selector that fails to answer fails the answer, so no plan stands on it" {
  @selector.broken() {
    @confidence() { printf 'prior\n'; }
    @select() { error "broken: no answer"; return 1; }
  }
  testing__selectors__load broken
  load_inline_selector
  make_proj

  run --separate-stderr testing__selectors__selections '["lib/alpha/a.sh"]' "$(@obj '.names' "$(@arr alpha)" '.added' "$(@arr)" '.areas' "$AREAS" '.suites' "$SUITES")"
  assert_failure
  assert_output ""
  [[ "$stderr" == *"broken: no answer"* ]]
}

@test "unclaimed: the files no ground_truth or prior selector claimed; an advisory claim counts for nothing" {
  selections='[{"id":"areas","confidence":"prior","tests":{},"claimed":["lib/a.sh"],"unclaimed":["stray.sh","new.sh"]},{"id":"judge","confidence":"advisory","tests":{},"claimed":["stray.sh"],"unclaimed":[]},{"id":"trace","confidence":"ground_truth","tests":{},"claimed":["new.sh"],"unclaimed":[]}]'
  run testing__selectors__unclaimed "$selections" '["lib/a.sh","stray.sh","new.sh"]'
  assert_output '["stray.sh"]'
}

@test "union: the per-suite union of every selection's tests, empty suites dropped" {
  selections='[{"id":"areas","confidence":"prior","tests":{"unit":["test/a.bats"],"crate":[]},"claimed":[],"unclaimed":[]},{"id":"trace","confidence":"ground_truth","tests":{"unit":["test/b.bats","test/a.bats"]},"claimed":[],"unclaimed":[]}]'
  run testing__selectors__union "$selections"
  assert_output '{"unit":["test/a.bats","test/b.bats"]}'

  run testing__selectors__union '[]'
  assert_output '{}'
}

@test "attribution: each selector's id, confidence, claims and tests, the unclaimed lists left off" {
  selections='[{"id":"areas","confidence":"prior","tests":{"unit":["test/a.bats"]},"claimed":["lib/a.sh"],"unclaimed":["stray.sh"]}]'
  run testing__selectors__attribution "$selections"
  assert_output '[{"id":"areas","confidence":"prior","claimed":["lib/a.sh"],"tests":{"unit":["test/a.bats"]}}]'
}

@test "areas: claims the files an area covers, leaves the rest, and selects the mapped areas' tests with their importers'" {
  make_proj

  run testing__selectors__select areas '["lib/beta/b.sh","stray.sh"]' "$(@obj '.names' "$(@arr beta)" '.added' "$(@arr)" '.areas' "$AREAS" '.suites' "$SUITES")"
  assert_success
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/beta/b.sh"]'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '["stray.sh"]'
  # alpha loads beta, so a change to beta selects alpha's test too.
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats","test/b.bats"]}'
}

@test "areas: reads the attached areas from the context when the caller supplied them" {
  make_proj
  attached='{"beta":{"paths":["lib/beta"],"tests":{"unit":["test/handed.bats"]},"inert":false,"full_suite":false}}'

  run testing__selectors__select areas '["lib/beta/b.sh"]' "$(@obj '.names' "$(@arr beta)" '.added' "$(@arr)" '.areas' "$AREAS" '.suites' "$SUITES" '.attached' "$attached")"
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/handed.bats"]}'
}
