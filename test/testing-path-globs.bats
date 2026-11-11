#!/usr/bin/env bats

# Glob matching (lib/testing/testing.awk, glob_matches / matches_any). The
# cases for each part of a glob and the sweep against sh case share this
# file: the sweep is the same matcher compared with its reference, not a
# separate concern.

setup() {
  load helpers/json_setup.bash
  load helpers/testing_rules.bash
}

@test "glob_matches: a literal name matches itself, and its dot is not a wildcard" {
  run testing_rule glob_matches '["api.sh", "api.sh"]'
  assert_output 'true'
  run testing_rule glob_matches '["apixsh", "api.sh"]'
  assert_output 'false'
}

@test "glob_matches: a star matches any run of characters" {
  run testing_rule glob_matches '["string.api.bats", "*.bats"]'
  assert_output 'true'
  run testing_rule glob_matches '[".bats", "*.bats"]'
  assert_output 'true'
}

@test "glob_matches: a question mark matches one character" {
  run testing_rule glob_matches '["a.sh", "?.sh"]'
  assert_output 'true'
  run testing_rule glob_matches '["ab.sh", "?.sh"]'
  assert_output 'false'
}

@test "glob_matches: a character class keeps its range" {
  run testing_rule glob_matches '["b.sh", "[a-c].sh"]'
  assert_output 'true'
  run testing_rule glob_matches '["d.sh", "[a-c].sh"]'
  assert_output 'false'
}

@test "glob_matches: a leading bang in a class negates it" {
  run testing_rule glob_matches '["b.sh", "[!a].sh"]'
  assert_output 'true'
  run testing_rule glob_matches '["a.sh", "[!a].sh"]'
  assert_output 'false'
}

@test "glob_matches: a class that never closes is literal text" {
  run testing_rule glob_matches '["[abc.sh", "[abc.sh"]'
  assert_output 'true'
  run testing_rule glob_matches '["a.sh", "[abc.sh"]'
  assert_output 'false'
}

@test "matches_any: true when one glob matches" {
  run testing_rule matches_any '["string.api.bats", ["*.go", "*.bats"]]'
  assert_output 'true'
}

@test "matches_any: false when none matches" {
  run testing_rule matches_any '["string.api.bats", ["*.go", "*.rs"]]'
  assert_output 'false'
}

@test "matches_any: an empty glob list never matches" {
  run testing_rule matches_any '["string.api.bats", []]'
  assert_output 'false'
}

@test "matches_any: a glob matches the whole name, so a partial name does not match" {
  run testing_rule matches_any '["string.api.bats.orig", ["*.bats"]]'
  assert_output 'false'
}

@test "glob parity: matches_any agrees with sh case across the corpus" {
  local names=(api.sh string.api.bats a.sh ab.sh '[abc.sh' README x.go)
  local globs=('*' '*.sh' '?.sh' '[a-c].sh' '[!a].sh' '[abc.sh' '*.bats' README)
  local name glob want got
  for name in "${names[@]}"; do
    for glob in "${globs[@]}"; do
      # Unquoted on purpose: quoting would make the pattern literal and the
      # comparison meaningless.
      # shellcheck disable=SC2254
      case "$name" in
        $glob) want='true' ;;
        *) want='false' ;;
      esac
      got="$(testing_rule matches_any "[\"$name\", [\"$glob\"]]")"
      [ "$got" = "$want" ] ||
        fail "case and matches_any disagree on name=$name glob=$glob: case=$want awk=$got"
    done
  done
}
