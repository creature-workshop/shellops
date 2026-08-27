#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/path/api.sh"
}

# Runs one path.jq def over a JSON input and prints the compact result, through
# the same -L wiring a production caller uses.
path_jq() {
  printf '%s' "$2" | jq -c -L "$__path__JQLIB" "include \"path\"; $1"
}

# ==========================================================================
# basename / stem
# ==========================================================================

@test "basename: takes everything after the last slash" {
  run path_jq 'basename' '"lib/string/api.sh"'
  assert_output '"api.sh"'
}

@test "basename: a name with no slash is itself" {
  run path_jq 'basename' '"api.sh"'
  assert_output '"api.sh"'
}

@test "stem: drops only the final extension" {
  run path_jq 'stem' '"test/string.api.bats"'
  assert_output '"string.api"'
}

@test "stem: an extensionless name is unchanged" {
  run path_jq 'stem' '"lib/testing/README"'
  assert_output '"README"'
}

# ==========================================================================
# ancestors / covers / covered_by
# ==========================================================================

@test "ancestors: lists the path and every directory above it, root first" {
  run path_jq 'ancestors' '"lib/string/api.sh"'
  assert_output '["lib","lib/string","lib/string/api.sh"]'
}

@test "ancestors: a single segment is its own only ancestor" {
  run path_jq 'ancestors' '"ops"'
  assert_output '["ops"]'
}

@test "covers: a path covers itself" {
  run path_jq 'covers("lib/string"; "lib/string")' 'null'
  assert_output 'true'
}

@test "covers: a directory covers what is under it" {
  run path_jq 'covers("lib"; "lib/string/api.sh")' 'null'
  assert_output 'true'
}

@test "covers: a shared name prefix is not coverage" {
  run path_jq 'covers("lib/string"; "lib/strings/api.sh")' 'null'
  assert_output 'false'
}

@test "covered_by: true when any path covers the file" {
  run path_jq 'covered_by(["cli", "lib/string"])' '"lib/string/api.sh"'
  assert_output 'true'
}

@test "covered_by: false when none does" {
  run path_jq 'covered_by(["cli", "lib/toml"])' '"lib/string/api.sh"'
  assert_output 'false'
}

@test "covered_by: an absent path list covers nothing" {
  run path_jq 'covered_by(null)' '"lib/string/api.sh"'
  assert_output 'false'
}

# ==========================================================================
# glob_regex / matches_any
# ==========================================================================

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

# ==========================================================================
# parity with the shell -- `case` is POSIX's own implementation of this
# pattern language (Pattern Matching Notation, the rules fnmatch codifies),
# so it is the reference glob_regex must agree with on every construct
# ==========================================================================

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
      got="$(jq -cn -L "$__path__JQLIB" --arg n "$name" --arg g "$glob" \
        'include "path"; $n | matches_any([$g])'
      )"
      [ "$got" = "$want" ] ||
        fail "case and matches_any disagree on name=$name glob=$glob: case=$want jq=$got"
    done
  done
}
