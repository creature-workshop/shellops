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
    @select() { @arr __load_inline_selector__arr_1 test/z.bats; @obj __load_inline_selector__obj_2 '.unit' "$__load_inline_selector__arr_1"; @arr __load_inline_selector__arr_3; @obj __select__out '.tests' "$__load_inline_selector__obj_2" '.claimed' "$__load_inline_selector__arr_3" '.unclaimed' "$1"; println "$__select__out"; }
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
  SUITES="$(testing__effective_suites '{"unit":{"runner":"sss","root":"test","glob":"*.bats"}}')"
}

@test "selectors: importing the module loads the area selector, a prior, and the trace selector, a ground truth" {
  run testing__selectors__names
  assert_struct '["areas","trace"]'

  run testing__selectors__confidence areas
  assert_output prior
}

@test "CONFIDENCE: the three words, and nothing else" {
  run printing @enum_values testing__selectors__CONFIDENCE
  assert_struct '["ground_truth","prior","advisory"]'
  assert_equal "$testing__selectors__CONFIDENCE_GROUND_TRUTH" ground_truth
  assert_equal "$testing__selectors__CONFIDENCE_ADVISORY" advisory
}

@test "load_all: a plugin under a copied-in root loads and registers under its filename's id" {
  testing__selectors__load_all "$(plugin_root demo)"
  run testing__selectors__names
  assert_struct '["areas","trace","demo"]'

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
  assert_struct '["areas","trace","inline"]'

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

  @arr at4 alpha
  @arr at5
  @wrap at6 shadow
  @obj at7 '.inline' "$at6"
  @obj at8 '.names' "$at4" '.added' "$at5" '.areas' "$AREAS" '.suites' "$SUITES" '.modes' "$at7"
  run --separate-stderr testing__selectors__selections '["lib/alpha/a.sh","stray.sh"]' "$at8"
  assert_success
  assert_equal "$(jq -c 'map(.id)' <<< "$output")" '["areas","trace","demo","inline"]'
  assert_equal "$(jq -c 'map(.confidence)' <<< "$output")" '["prior","ground_truth","prior","advisory"]'
  assert_equal "$(jq -c 'map(.mode)' <<< "$output")" '["active","active","active","shadow"]'
  assert_equal "$(jq -c '.[0].claimed' <<< "$output")" '["lib/alpha/a.sh"]'
  assert_equal "$(jq -c '.[3].tests' <<< "$output")" '{"unit":["test/z.bats"]}'
}

@test "selections: a selector whose mode is outside the set fails the answer, so no plan stands on it" {
  make_proj
  @arr at9 alpha
  @arr at10
  @wrap at11 loud
  @obj at12 '.areas' "$at11"
  @obj at13 '.names' "$at9" '.added' "$at10" '.areas' "$AREAS" '.suites' "$SUITES" '.modes' "$at12"
  run --separate-stderr testing__selectors__selections '["lib/alpha/a.sh"]' "$at13"
  assert_failure
  assert_output ""
  [[ "$stderr" == *"selector 'areas' is set to mode 'loud'"* ]]
}

@test "MODE: active and shadow, active when the config names nothing, a word outside the set refused" {
  run printing @enum_values testing__selectors__MODE
  assert_struct '["active","shadow"]'

  run testing__selectors__mode trace '{"trace":"shadow"}'
  assert_output shadow
  run testing__selectors__mode areas '{"trace":"shadow"}'
  assert_output active
  run testing__selectors__mode trace '{"trace":"loud"}'
  assert_failure
  assert_output --partial "selector 'trace' is set to mode 'loud', not one of active, shadow"
}

@test "selections: a selector that fails to answer fails the answer, so no plan stands on it" {
  @selector.broken() {
    @confidence() { printf 'prior\n'; }
    @select() { error "broken: no answer"; return 1; }
  }
  testing__selectors__load broken
  load_inline_selector
  make_proj

  @arr at14 alpha
  @arr at15
  @obj at16 '.names' "$at14" '.added' "$at15" '.areas' "$AREAS" '.suites' "$SUITES"
  run --separate-stderr testing__selectors__selections '["lib/alpha/a.sh"]' "$at16"
  assert_failure
  assert_output ""
  [[ "$stderr" == *"broken: no answer"* ]]
}

@test "unclaimed: the files no active ground_truth or prior selector claimed; an advisory or shadow claim counts for nothing" {
  selections='[{"id":"areas","confidence":"prior","mode":"active","tests":{},"claimed":["lib/a.sh"],"unclaimed":["stray.sh","new.sh","dark.sh"]},{"id":"judge","confidence":"advisory","mode":"active","tests":{},"claimed":["stray.sh"],"unclaimed":[]},{"id":"trace","confidence":"ground_truth","mode":"active","tests":{},"claimed":["new.sh"],"unclaimed":[]},{"id":"dark","confidence":"ground_truth","mode":"shadow","tests":{},"claimed":["dark.sh"],"unclaimed":[]}]'
  run testing__selectors__unclaimed "$selections" '["lib/a.sh","stray.sh","new.sh","dark.sh"]'
  assert_struct '["dark.sh","stray.sh"]'
}

@test "union: the per-suite union of every active selection's tests, empty suites dropped, shadow left out" {
  selections='[{"id":"areas","confidence":"prior","mode":"active","tests":{"unit":["test/a.bats"],"crate":[]},"claimed":["lib/a.sh"],"unclaimed":[]},{"id":"trace","confidence":"ground_truth","mode":"active","tests":{"unit":["test/b.bats","test/a.bats"]},"claimed":[],"unclaimed":["lib/a.sh"]},{"id":"dark","confidence":"ground_truth","mode":"shadow","tests":{"unit":["test/dark.bats"]},"claimed":["lib/a.sh"],"unclaimed":[]}]'
  run testing__selectors__union "$selections" '["lib/a.sh"]'
  assert_struct '{"unit":["test/a.bats","test/b.bats"]}'

  run testing__selectors__union '[]' '["lib/a.sh"]'
  assert_struct '{}'
}

@test "union: when an active ground truth claims every changed file, the priors' tests are left out" {
  selections='[{"id":"areas","confidence":"prior","mode":"active","tests":{"unit":["test/a.bats","test/wide.bats"]},"claimed":["lib/a.sh"],"unclaimed":[]},{"id":"trace","confidence":"ground_truth","mode":"active","tests":{"unit":["test/a.bats"]},"claimed":["lib/a.sh"],"unclaimed":[]},{"id":"judge","confidence":"advisory","mode":"active","tests":{"unit":["test/adv.bats"]},"claimed":[],"unclaimed":[]}]'
  run testing__selectors__union "$selections" '["lib/a.sh"]'
  assert_struct '{"unit":["test/a.bats","test/adv.bats"]}'

  # One file the ground truth does not claim keeps the priors in.
  run testing__selectors__union "$selections" '["lib/a.sh","lib/b.sh"]'
  assert_struct '{"unit":["test/a.bats","test/adv.bats","test/wide.bats"]}'

  # A run that names no changed files keeps the priors in too.
  run testing__selectors__union "$selections" '[]'
  assert_struct '{"unit":["test/a.bats","test/adv.bats","test/wide.bats"]}'
}

@test "union: a settled run leaves out only the priors' tests the ground truth knows; a test it has no entry for stays as the prior selected it" {
  prior='{"id":"areas","confidence":"prior","mode":"active","tests":{"unit":["test/a.bats","test/wide.bats"],"crate":["engine/x"]},"claimed":["lib/a.sh"],"unclaimed":[]}'
  trace='{"id":"trace","confidence":"ground_truth","mode":"active","tests":{"unit":["test/a.bats"]},"claimed":["lib/a.sh"],"unclaimed":[],"known":{"unit":["test/a.bats","test/b.bats"]}}'
  run testing__selectors__union "[$prior,$trace]" '["lib/a.sh"]'
  assert_struct '{"unit":["test/a.bats","test/wide.bats"],"crate":["engine/x"]}'

  # Once the map holds an entry for wide.bats, the ground truth's word on it is the last.
  @set trace "$trace" '.known.unit' '["test/a.bats","test/b.bats","test/wide.bats"]'
  @arr both "$prior" "$trace"
  run testing__selectors__union "$both" '["lib/a.sh"]'
  assert_struct '{"unit":["test/a.bats"],"crate":["engine/x"]}'

  # A ground truth that names no known set speaks for every test.
  @set trace "$trace" '.known' '{}'
  @arr both "$prior" "$trace"
  run testing__selectors__union "$both" '["lib/a.sh"]'
  assert_struct '{"unit":["test/a.bats","test/wide.bats"],"crate":["engine/x"]}'
}

@test "attribution: each selector's id, confidence, mode, claims and tests, the unclaimed lists left off" {
  selections='[{"id":"areas","confidence":"prior","mode":"active","tests":{"unit":["test/a.bats"]},"claimed":["lib/a.sh"],"unclaimed":["stray.sh"]}]'
  run testing__selectors__attribution "$selections"
  assert_struct '[{"id":"areas","confidence":"prior","mode":"active","claimed":["lib/a.sh"],"tests":{"unit":["test/a.bats"]}}]'
}

@test "areas: claims the files an area covers, leaves the rest, and selects the mapped areas' tests with their importers'" {
  make_proj

  @arr at17 beta
  @arr at18
  @obj at19 '.names' "$at17" '.added' "$at18" '.areas' "$AREAS" '.suites' "$SUITES"
  run testing__selectors__select areas '["lib/beta/b.sh","stray.sh"]' "$at19"
  assert_success
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["lib/beta/b.sh"]'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '["stray.sh"]'
  # alpha loads beta, so a change to beta selects alpha's test too.
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/a.bats","test/b.bats"]}'
}

@test "areas: reads the attached areas from the context when the caller supplied them" {
  make_proj
  attached='{"beta":{"paths":["lib/beta"],"tests":{"unit":["test/handed.bats"]},"inert":false,"full_suite":false}}'

  @arr at20 beta
  @arr at21
  @obj at22 '.names' "$at20" '.added' "$at21" '.areas' "$AREAS" '.suites' "$SUITES" '.attached' "$attached"
  run testing__selectors__select areas '["lib/beta/b.sh"]' "$at22"
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{"unit":["test/handed.bats"]}'
}

# The project of make_proj with two out-of-tree suites beside unit: e2e
# depends on beta, smoke declares nothing. Both roots hold test files.
make_reaching_proj() {
  make_proj
  mkdir -p "$TEST_PROJ/e2e" "$TEST_PROJ/smoke" "$TEST_PROJ/docs"
  touch "$TEST_PROJ/e2e/one.bats" "$TEST_PROJ/e2e/two.bats" "$TEST_PROJ/smoke/s.bats" "$TEST_PROJ/docs/guide.md"
  AREAS="$(jq -c '. + {docs: {paths: ["docs"], tests: {}, inert: true, full_suite: false}}' <<< "$AREAS")"
  SUITES="$(testing__effective_suites '{"unit":{"runner":"sss","root":"test","glob":"*.bats"},"e2e":{"runner":"sss","root":"e2e","glob":"*.bats","reach":"out_of_tree","depends_on":["beta"]},"smoke":{"runner":"sss","root":"smoke","glob":"*.bats","reach":"out_of_tree"}}')"
}

@test "areas: a change under an out-of-tree suite's depends_on area selects the suite whole" {
  make_reaching_proj

  @arr at23 beta
  @arr at24
  @obj at25 '.names' "$at23" '.added' "$at24" '.areas' "$AREAS" '.suites' "$SUITES"
  run --separate-stderr testing__selectors__select areas '["lib/beta/b.sh"]' "$at25"
  assert_success
  assert_equal "$(jq -c '.tests.e2e' <<< "$output")" '["e2e/one.bats","e2e/two.bats"]'
}

@test "areas: an out-of-tree suite with no depends_on is selected whole by any change to code, and by none to an inert area" {
  make_reaching_proj

  @arr at26 alpha
  @arr at27
  @obj at28 '.names' "$at26" '.added' "$at27" '.areas' "$AREAS" '.suites' "$SUITES"
  run --separate-stderr testing__selectors__select areas '["lib/alpha/a.sh"]' "$at28"
  assert_success
  assert_equal "$(jq -c '.tests.smoke' <<< "$output")" '["smoke/s.bats"]'
  assert_equal "$(jq -c '.tests | has("e2e")' <<< "$output")" false

  @arr at29 docs
  @arr at30
  @obj at31 '.names' "$at29" '.added' "$at30" '.areas' "$AREAS" '.suites' "$SUITES"
  run --separate-stderr testing__selectors__select areas '["docs/guide.md"]' "$at31"
  assert_success
  assert_equal "$(jq -c '.tests' <<< "$output")" '{}'
}

@test "areas: an out-of-tree suite with no root is left to its runner, with a note" {
  make_reaching_proj
  rootless="$(testing__effective_suites '{"unit":{"runner":"sss","root":"test","glob":"*.bats"},"smoke":{"runner":"sss","reach":"out_of_tree"}}')"

  @arr at32 alpha
  @arr at33
  @obj at34 '.names' "$at32" '.added' "$at33" '.areas' "$AREAS" '.suites' "$rootless"
  run --separate-stderr testing__selectors__select areas '["lib/alpha/a.sh"]' "$at34"
  assert_success
  assert_equal "$(jq -c '.tests | has("smoke")' <<< "$output")" false
  [[ "$stderr" == *"out-of-tree suite 'smoke' has no root"* ]]
}

@test "areas: a declared test file counts as covered by the areas that list it" {
  make_proj

  @arr at35 beta
  @arr at36
  @obj at37 '.names' "$at35" '.added' "$at36" '.areas' "$AREAS" '.suites' "$SUITES"
  run testing__selectors__select areas '["test/b.bats"]' "$at37"
  assert_success
  assert_equal "$(jq -c '.claimed' <<< "$output")" '["test/b.bats"]'
  assert_equal "$(jq -c '.unclaimed' <<< "$output")" '[]'
}
