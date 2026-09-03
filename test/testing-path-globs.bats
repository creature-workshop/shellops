#!/usr/bin/env bats

# Glob matching (lib/testing/jq/testing.jq, glob_regex / matches_any). The
# construct cases and the sh-case parity sweep share this file: parity is
# the same matcher held against its reference, not a separate concern.

setup() {
  load helpers/json_setup.bash
}

# Runs one testing.jq def over a JSON input and prints the compact result,
# through the same -L wiring a production caller uses.
path_jq() {
  printf '%s' "$2" | jq -c -L "$SHELLOPS_DIR/lib/testing/jq" "include \"testing\"; $1"
}

@test "glob_regex: a literal name anchors and escapes the dot" {
  run path_jq 'glob_regex' '"api.sh"'
  assert_output '"^api\\.sh$"'
}

@test "glob_regex: star becomes the any-run wildcard" {
  run path_jq 'glob_regex' '"*.bats"'
  assert_output '"^.*\\.bats$"'
}

@test "glob_regex: question mark matches one character" {
  run path_jq 'glob_regex' '"?.sh"'
  assert_output '"^.\\.sh$"'
}

@test "glob_regex: a character class keeps its range" {
  run path_jq 'glob_regex' '"[a-c].sh"'
  assert_output '"^[a-c]\\.sh$"'
}

@test "glob_regex: a leading bang in a class becomes negation" {
  run path_jq 'glob_regex' '"[!a].sh"'
  assert_output '"^[^a]\\.sh$"'
}

@test "glob_regex: an unclosed class is re-read as literal text" {
  run path_jq 'glob_regex' '"[abc.sh"'
  assert_output '"^\\[abc\\.sh$"'
}

@test "matches_any: true when one glob matches" {
  run path_jq 'matches_any(["*.go", "*.bats"])' '"string.api.bats"'
  assert_output 'true'
}

@test "matches_any: false when none matches" {
  run path_jq 'matches_any(["*.go", "*.rs"])' '"string.api.bats"'
  assert_output 'false'
}

@test "matches_any: an empty glob list never matches" {
  run path_jq 'matches_any([])' '"string.api.bats"'
  assert_output 'false'
}

@test "matches_any: a glob anchors, so a partial name does not match" {
  run path_jq 'matches_any(["*.bats"])' '"string.api.bats.orig"'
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
      got="$(jq -cn -L "$SHELLOPS_DIR/lib/testing/jq" --arg n "$name" --arg g "$glob" \
        'include "testing"; $n | matches_any([$g])'
      )"
      [ "$got" = "$want" ] ||
        fail "case and matches_any disagree on name=$name glob=$glob: case=$want jq=$got"
    done
  done
}
