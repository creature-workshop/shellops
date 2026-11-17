#!/usr/bin/env bats
# Covers lib/certification/api.sh: the certification kind, shellops' own
# certifications under .scripts, and certifying a candidate through a plugin loaded
# from a fixture.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/certification/api.sh"
  certification__load_all "$SHELLOPS_DIR/.scripts"
}

load_fixture_certifications() {
  cp "$TEST_DIR/fixtures/certification/checks.certification.op.sh" "$BATS_TEST_TMPDIR/"
  certification__load_all "$BATS_TEST_TMPDIR"
}

@test "certification__names: every certification plugin under lib and shellops' own under .scripts, alpha, beta and rc among them" {
  run certification__names
  assert_success
  @len count "$output"
  assert_equal "$count" "$(find "$SHELLOPS_DIR/lib" "$SHELLOPS_DIR/.scripts" -name '*.certification.op.sh' | wc -l)"
  assert_output --partial '"alpha"'
  assert_output --partial '"beta"'
  assert_output --partial '"rc"'
}

@test "every certification plugin answers the required method, certify" {
  __missing=""
  @join joined "$(certification__names)" ' '
  for __name in $joined; do
    command -v "$(kinds__fn "$__name" certify)" > /dev/null 2>&1 \
      || __missing="$__missing $__name"
  done
  assert_equal "$__missing" ""
}

@test "certification__summary: a certification says what earns it" {
  run certification__summary beta
  assert_success
  assert_output --partial "pipeline green"
}

@test "certification__certify: asks the plugin named about the candidate and prints its verdicts, each a check with its state and run" {
  load_fixture_certifications

  run --separate-stderr certification__certify checks abc123
  assert_success
  assert_equal "$(json_of "$output")" '[{"check":"checks","state":"success","url":"https://checks/abc123"}]'
}

@test "certification__certify: an unknown certification is refused, naming the ones there are" {
  run certification__certify balloon abc123
  assert_failure
  assert_output --partial "Unknown certification: balloon"
}
