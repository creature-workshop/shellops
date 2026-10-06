#!/usr/bin/env bats
# Covers lib/sites/api.sh: the site kind, branch and homebrew-tap as the plugins
# shellops ships, whether a site names a kind and which, and putting a version at a
# site through the plugin its kind names, shown on a site of another kind
# loaded from a fixture.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/sites/api.sh"

}

load_fixture_sites() {
  cp "$TEST_DIR/fixtures/sites/environment.site.op.sh" "$BATS_TEST_TMPDIR/"
  sites__load_sites "$BATS_TEST_TMPDIR"
}

environment() {
  @obj '.kind' environment '.environment' "$1"
}

@test "sites__names: every site plugin under lib, branch and homebrew-tap among them" {
  run sites__names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.site.op.sh' | wc -l)"
  assert_output --partial '"branch"'
  assert_output --partial '"homebrew-tap"'
}

@test "every site plugin answers the required role, put" {
  __missing=""
  for __name in $(@join "$(sites__names)" ' '); do
    command -v "$(kinds__fn "$__name" put)" > /dev/null 2>&1 \
      || __missing="$__missing $__name"
  done
  assert_equal "$__missing" ""
}

@test "sites__is_kinded: a site naming a kind, and an inert one naming none" {
  assert_equal "$(sites__is_kinded "$(@obj '.kind' branch '.branch' main)")" true
  assert_equal "$(sites__is_kinded "$(@obj '.approvers' "$(@arr sre)")")" false
}

@test "sites__kind_of: the plugin a site names" {
  run sites__kind_of "$(@obj '.kind' branch '.branch' main)"
  assert_success
  assert_output branch
}

@test "sites__kind_of: a site naming no kind, or one no plugin is registered under, is refused" {
  run sites__kind_of "$(@obj '.branch' main)"
  assert_failure
  assert_output --partial "a site names its kind, and this one does not"

  run sites__kind_of "$(@obj '.kind' balloon)"
  assert_failure
  assert_output --partial "Unknown site: balloon"
}

@test "sites__put: puts the version through the plugin the site's kind names" {
  load_fixture_sites

  run sites__put production "$(environment live)" "$(@obj '.tag' 1.2.0 '.commit' abc123)"
  assert_success
  assert_output --partial "Deployed abc123 (1.2.0) at production in live."
}

@test "sites__put: a site the plugin refuses is refused, saying why" {
  load_fixture_sites

  run sites__put production "$(@obj '.kind' environment)" "$(@obj '.tag' 1.2.0 '.commit' abc123)"
  assert_failure
  assert_output --partial "a site names its environment, and this one does not"
}

@test "sites__describe: one line per plugin, name then summary" {
  run sites__describe
  assert_success
  assert_line --partial "branch"
  assert_line --partial "One branch of a repository"
}
