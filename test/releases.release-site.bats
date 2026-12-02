#!/usr/bin/env bats
# Covers the release site: a version's tag gets a release on the site's
# repository, through that repository's forge, with the release notes as the
# body. The forge call and the notes are stubbed to record what they were
# handed.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash

  untraced import "$SHELLOPS_DIR/lib/sites/api.sh"

  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  OPTS="$BATS_TEST_TMPDIR/options"
  forge__publish_release() { printf '%s\n' "$1" > "$OPTS"; echo publish >> "$CALLS"; }
  releases__mirror__notes() { echo "notes $2 $3" >> "$CALLS"; @copy "$1" "the notes of $2"; }

  export FORGE_ADMIN_TOKEN=home-tok
  export PUBLIC_TOKEN=public-tok
  SITE='{"kind":"release","repository":{"kind":"worktree","forge":"github","remote":"public-github","host":"https://github.com","owner":"acme","repo":"tool","token_env":"PUBLIC_TOKEN"}}'
  VERSION='{"tag":"1.2.0","commit":"abc123"}'
}

# Reads field $1 of the options the forge was handed.
option() {
  @get __option__out "$(cat "$OPTS")" "$1" ''
  println "$__option__out"
}

@test "the release site: the tag gets a release on the repository's forge, with the notes as the body and the repository's token" {
  run sites__put public-github-release "$SITE" "$VERSION"
  assert_success
  assert_equal "$(cat "$CALLS")" "$(printf '%s\n' 'notes 1.2.0 home-tok' publish)"
  assert_equal "$(option .forge)" github
  assert_equal "$(option .host)" https://github.com
  assert_equal "$(option .owner)" acme
  assert_equal "$(option .repo)" tool
  assert_equal "$(option .tag)" 1.2.0
  assert_equal "$(option .body)" "the notes of 1.2.0"
  assert_equal "$(option .token)" public-tok
}

@test "the release site: a repository that names no forge is refused, and nothing is published" {
  run sites__put somewhere '{"kind":"release","repository":{"kind":"worktree","remote":"origin"}}' "$VERSION"
  assert_failure
  assert_output --partial "a release site names a repository on a forge"
  assert_equal "$(cat "$CALLS")" ""
}

@test "the release site: a version that names no tag is refused" {
  run sites__put public-github-release "$SITE" '{"commit":"abc123"}'
  assert_failure
  assert_output --partial "a release is for a tag"
  assert_equal "$(cat "$CALLS")" ""
}

@test "the release site: a token variable that is unset is refused, and nothing is published" {
  unset PUBLIC_TOKEN
  run sites__put public-github-release "$SITE" "$VERSION"
  assert_failure
  assert_output --partial "PUBLIC_TOKEN is unset"
  assert_equal "$(cat "$CALLS")" ""
}

@test "the release site: notes that cannot be read stop the release" {
  releases__mirror__notes() { return 1; }
  run sites__put public-github-release "$SITE" "$VERSION"
  assert_failure
  assert_equal "$(cat "$CALLS")" ""
}
