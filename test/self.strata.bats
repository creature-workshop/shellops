#!/usr/bin/env bats
# lib/self/strata: self__strata__ensure fetches the strata commit it is
# given into shellops' cache, with the shell-logs commit strata pins beside
# it, as plain files, and exports SILT_DIR; asked again it fetches nothing;
# a second commit replaces the first; a commit the forge does not hold
# fails, naming it, and leaves nothing behind; and with no STRATA_URL the
# repository is strata.git beside shellops' origin.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/fixtures.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  COMMIT="$(self__fixture_strata_forge "$FORGE")"

  export SHELLOPS_DIR="$BATS_TEST_TMPDIR/shellops"
  mkdir -p "$SHELLOPS_DIR"
  export STRATA_URL="$FORGE/strata.git"
  CACHE="$SHELLOPS_DIR/.ops/cache/strata"
}

@test "self__strata__ensure: fetches the commit and the shell-logs commit it pins as plain files, and exports SILT_DIR" {
  self__strata__ensure "$COMMIT"

  assert_equal "$SILT_DIR" "$CACHE/$COMMIT/shell/silt"
  assert [ -f "$CACHE/$COMMIT/shell/silt/api.sh" ]
  assert [ -f "$CACHE/$COMMIT/shell/.logs/shell/log/api.sh" ]
  assert [ ! -e "$CACHE/$COMMIT/.git" ]
  assert [ ! -e "$CACHE/$COMMIT/shell/.logs/.git" ]

  run sh -c '. "$SILT_DIR/api.sh" && silt__fixture_answer'
  assert_output "silt"
}

@test "self__strata__ensure: asked again for a commit that is present, it fetches nothing" {
  self__strata__ensure "$COMMIT"
  touch "$CACHE/$COMMIT/marker"

  STRATA_URL="$BATS_TEST_TMPDIR/nowhere.git" run self__strata__ensure "$COMMIT"

  assert_success
  assert_output ""
  assert [ -f "$CACHE/$COMMIT/marker" ]
}

@test "self__strata__ensure: a second commit is fetched and the first one's tree is removed" {
  self__strata__ensure "$COMMIT"
  rm -rf "$FORGE"
  mkdir -p "$FORGE/again"
  __second="$(self__fixture_strata_forge "$FORGE/again")"

  STRATA_URL="$FORGE/again/strata.git" self__strata__ensure "$__second"

  assert_equal "$SILT_DIR" "$CACHE/$__second/shell/silt"
  assert_equal "$(ls "$CACHE")" "$__second"
}

@test "self__strata__ensure: a commit the forge does not hold fails, naming the commit and the repository, and leaves nothing in the cache" {
  __absent=0000000000000000000000000000000000000001

  run self__strata__ensure "$__absent"

  assert_failure
  assert_output --partial "strata at $__absent could not be fetched from $FORGE/strata.git"
  assert_equal "$(ls "$CACHE")" ""
}

@test "self__strata__ensure: with no STRATA_URL, strata is strata.git beside the repository shellops' origin names" {
  unset STRATA_URL
  git -C "$SHELLOPS_DIR" init -q
  git -C "$SHELLOPS_DIR" remote add origin "$FORGE/shellops.git"

  self__strata__ensure "$COMMIT"

  assert [ -f "$CACHE/$COMMIT/shell/silt/api.sh" ]
}

@test "self__strata__ensure: with no STRATA_URL and no origin, it fails saying to set STRATA_URL" {
  unset STRATA_URL

  run self__strata__ensure "$COMMIT"

  assert_failure
  assert_output --partial "has no origin to find strata beside; set STRATA_URL"
}
