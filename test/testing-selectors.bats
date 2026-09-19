#!/usr/bin/env bats

# Selectors (lib/testing/selectors/api.sh): the kind, its confidence set, and the
# answers every registered selector gives for a change.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/selectors/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
}

teardown() {
  rm -rf "${TEST_TMP:-}"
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

@test "CONFIDENCE: the three words, and nothing else" {
  run @enum_values testing__selectors__CONFIDENCE
  assert_output '["ground_truth","prior","advisory"]'
  assert_equal "$testing__selectors__CONFIDENCE_GROUND_TRUTH" ground_truth
  assert_equal "$testing__selectors__CONFIDENCE_ADVISORY" advisory
}

@test "load_all: a plugin under a copied-in root loads and registers under its filename's id" {
  testing__selectors__load_all "$(plugin_root demo)"
  run testing__selectors__names
  assert_output '["demo"]'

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
  assert_output '["inline"]'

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

  run --separate-stderr testing__selectors__selections '["lib/a.sh"]' '{}'
  assert_success
  assert_equal "$(jq -c 'map(.id)' <<< "$output")" '["demo","inline"]'
  assert_equal "$(jq -c 'map(.confidence)' <<< "$output")" '["prior","advisory"]'
  assert_equal "$(jq -c '.[1].tests' <<< "$output")" '{"unit":["test/z.bats"]}'
  assert_equal "$(jq -c '.[0].unclaimed' <<< "$output")" '["lib/a.sh"]'
}

@test "selections: a selector that fails to answer fails the answer, so no plan stands on it" {
  @selector.broken() {
    @confidence() { printf 'prior\n'; }
    @select() { error "broken: no answer"; return 1; }
  }
  testing__selectors__load broken
  load_inline_selector

  run --separate-stderr testing__selectors__selections '["lib/a.sh"]' '{}'
  assert_failure
  assert_output ""
  [[ "$stderr" == *"broken: no answer"* ]]
}
