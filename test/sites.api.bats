#!/usr/bin/env bats
# Covers lib/sites/api.sh: the site kind, forges as the plugin shellops
# ships, whether a site names a kind and which, and staging, proving and
# reaching a site through the plugin its kind names, shown on a site of
# another kind loaded from a fixture.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/sites/api.sh"

  REACHES="$BATS_TEST_TMPDIR/reaches"
  : > "$REACHES"
  targets__reach() { printf '%s %s\n' "$(@get "$1" '.branch')" "$2" >> "$REACHES"; }
}

load_fixture_sites() {
  cp "$TEST_DIR/fixtures/sites/deployment.site.op.sh" "$BATS_TEST_TMPDIR/"
  sites__load_sites "$BATS_TEST_TMPDIR"
}

deployment() {
  @obj '.kind' deployment '.environment' "$1"
}

@test "sites__names: every site plugin under lib, forges among them" {
  run sites__names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.site.op.sh' | wc -l)"
  assert_output --partial '"forges"'
}

@test "every site plugin answers the required roles, stage, prove and reach" {
  __missing=""
  for __name in $(@join "$(sites__names)" ' '); do
    for __role in stage prove reach; do
      command -v "$(kinds__fn "$__name" "$__role")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__role"
    done
  done
  assert_equal "$__missing" ""
}

@test "sites__is_kinded: a site naming a kind, and an inert one naming none" {
  assert_equal "$(sites__is_kinded "$(@obj '.kind' forges '.forges' "$(@arr)")")" true
  assert_equal "$(sites__is_kinded "$(@obj '.approvers' "$(@arr sre)")")" false
}

@test "sites__kind_of: the plugin a site names" {
  run sites__kind_of "$(@obj '.kind' forges '.forges' "$(@arr)")"
  assert_success
  assert_output forges
}

@test "sites__kind_of: a site naming no kind, or one no plugin is registered under, is refused" {
  run sites__kind_of "$(@obj '.forges' "$(@arr)")"
  assert_failure
  assert_output --partial "a site names its kind, and this one does not"

  run sites__kind_of "$(@obj '.kind' balloon)"
  assert_failure
  assert_output --partial "Unknown site: balloon"
}

@test "sites__stage: stages a candidate through the plugin the site's kind names" {
  load_fixture_sites

  run sites__stage staging "$(deployment beta)" abc123
  assert_success
  assert_output --partial "Staged abc123 at staging in beta."
}

@test "sites__stage: a site the plugin cannot stage is refused, saying why" {
  load_fixture_sites

  run sites__stage staging "$(@obj '.kind' deployment)" abc123
  assert_failure
  assert_output --partial "a site names its environment, and this one does not"
}

@test "sites__prove: prints the site's verdicts on the candidate" {
  load_fixture_sites

  run --separate-stderr sites__prove staging "$(deployment beta)" abc123
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '[{"name":"beta","state":"success","url":"https://checks/abc123"}]'
}

@test "sites__reach: reaches the site with the tag's commit, then its targets" {
  load_fixture_sites

  run sites__reach production "$(deployment live)" 1.2.0 abc123 "$(@arr "$(@obj '.kind' forge-branch '.branch' main)")"
  assert_success
  assert_output --partial "Deployed abc123 (1.2.0) at production in live."
  assert_equal "$(cat "$REACHES")" "main abc123"
}

@test "sites__describe: one line per plugin, name then summary" {
  run sites__describe
  assert_success
  assert_line --partial "forges"
  assert_line --partial "A set of forges"
}
