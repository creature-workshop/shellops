#!/usr/bin/env bats
# lib/self/cache: self__cache__ensure fetches a commit of a repository into
# the cache as plain files, with the submodules it pins listed beside it;
# asked again it fetches nothing, and self__cache__present prints whether
# a tree is there; a second commit sits beside the first,
# and self__cache__prune removes the trees a caller no longer names; a
# commit the forge does not hold fails, naming it, and leaves nothing
# behind; and a mount links one tree into another by a relative path.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/trees/fixtures.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  COMMIT="$(git__trees__fixture_strata_forge "$FORGE")"
  CACHE="$BATS_TEST_TMPDIR/cache"
  mkdir -p "$CACHE"
}

# The names of the entries under the cache directory $1, sorted and space-joined.
entries_under() {
  find "$1" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | tr '\n' ' '
}

# The names $@, sorted and space-joined the way entries_under prints them.
sorted() {
  printf '%s\n' "$@" | sort | tr '\n' ' '
}

@test "self__cache__ensure: fetches the commit as plain files, lists the submodules it pins beside it, and sets the entry" {
  self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"

  assert_equal "$__self__cache__entry__dir" "$CACHE/strata/$COMMIT"
  assert [ -f "$CACHE/strata/$COMMIT/shell/silt/api.sh" ]
  assert [ ! -e "$CACHE/strata/$COMMIT/.git" ]
  assert [ ! -e "$CACHE/strata/$COMMIT/shell/.logs/shell" ]

  run self__cache__gitlinks "$CACHE" strata "$COMMIT"
  assert_success
  assert_line --partial "shell/.logs "
  assert_line --partial "shell/.ops "
  assert_equal "${#lines[@]}" 2
}

@test "self__cache__ensure: asked again for a commit that is present, it fetches nothing" {
  self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"
  touch "$CACHE/strata/$COMMIT/marker"

  run self__cache__ensure "$CACHE" strata "$BATS_TEST_TMPDIR/nowhere.git" "$COMMIT"

  assert_success
  assert_output ""
  assert [ -f "$CACHE/strata/$COMMIT/marker" ]
}

@test "self__cache__present: true for a commit whose tree is in the cache, and false for one that is not" {
  assert_equal "$(self__cache__present "$CACHE" strata "$COMMIT")" false

  self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"

  assert_equal "$(self__cache__present "$CACHE" strata "$COMMIT")" true
  assert_equal "$(self__cache__present "$CACHE" shell-logs "$COMMIT")" false
}

@test "self__cache__ensure: a second commit is fetched beside the first, and self__cache__prune keeps the commits it names and another shell's fetch in flight" {
  self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"
  __second="$(git__trees__fixture_later "$FORGE/strata.git" shell/silt/later.sh '# a later library')"

  self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$__second"
  assert_equal "$__self__cache__entry__dir" "$CACHE/strata/$__second"
  assert_equal "$(entries_under "$CACHE/strata")" "$(sorted "$COMMIT" "$COMMIT.gitlinks" "$__second" "$__second.gitlinks")"

  mkdir "$CACHE/strata/$COMMIT.4242"
  touch "$CACHE/strata/$COMMIT.4242.gitlinks"
  self__cache__prune "$CACHE" strata "$COMMIT" "$__second"
  assert_equal "$(entries_under "$CACHE/strata")" "$(sorted "$COMMIT" "$COMMIT.gitlinks" "$COMMIT.4242" "$COMMIT.4242.gitlinks" "$__second" "$__second.gitlinks")"

  self__cache__prune "$CACHE" strata "$__second"
  assert_equal "$(entries_under "$CACHE/strata")" "$(sorted "$COMMIT.4242" "$COMMIT.4242.gitlinks" "$__second" "$__second.gitlinks")"
}

@test "self__cache__ensure: a commit the forge does not hold fails, naming the commit and the repository, and leaves nothing in the cache" {
  __absent=0000000000000000000000000000000000000001

  run self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$__absent"

  assert_failure
  assert_output --partial "strata at $__absent could not be fetched from $FORGE/strata.git"
  assert_equal "$(ls "$CACHE/strata" 2>/dev/null)" ""
}

@test "self__cache__mount: links one tree into another at the path it is pinned at, by a relative path the cache can move with" {
  self__cache__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"
  __logs="$(git -C "$FORGE/shell-logs.git" rev-parse main)"
  self__cache__ensure "$CACHE" shell-logs "$FORGE/shell-logs.git" "$__logs"

  self__cache__mount "$CACHE" strata "$COMMIT" shell/.logs shell-logs "$__logs"

  assert_equal "$(readlink "$CACHE/strata/$COMMIT/shell/.logs")" "../../../shell-logs/$__logs"
  assert [ -f "$CACHE/strata/$COMMIT/shell/.logs/shell/log/api.sh" ]
  run sh -c '. "$1/shell/silt/api.sh" && silt__fixture_answer' sh "$CACHE/strata/$COMMIT"
  assert_output "silt"
}
