#!/usr/bin/env bats
# Covers lib/releases/_land.sh, the trunk's job after a landing in a
# repository writing the counter format: the name the trunk's lock
# holds, the version a landing is on (the lock's or the one the reviews
# since the last stable earn, whichever is higher), the dev tag on the merge
# commit with the version's next counter, the tag retried past a counter
# another run took, and two landings in a row leaving the trunk with no
# commit between them.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  import "$SHELLOPS_DIR/lib/releases/_land.sh"

  ORIGIN="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/origin.git")"
  WORK="$(git__fixture_clone "$ORIGIN" "$BATS_TEST_TMPDIR/work")"
  write_manifest
  write_record 0.67.0-dev
  git_w add manifest.json .ops/lock
  git_w commit -q -m "manifest and record"
  git_w push -q origin main
  cd "$WORK" || return 1
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
  export RELEASE_PUSH_ATTEMPTS=3

  # The forge as the job reads it: the reviews merged since the last stable,
  # none unless a case says otherwise, on main.
  REVIEWS='[]'
  forge__merged_reviews_since() { printf '%s\n' "$REVIEWS"; }
  forge__default_branch() { echo main; }
  # Check C, covered by test/releases.tested.bats, passes unless a case says otherwise.
  releases__tested__assert() { :; }
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A manifest the schema accepts, declaring the counter format and no
# ecosystem: the manifest fixture with the format added.
write_manifest() {
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$WORK/manifest.json" '."version-format"' '"counter"'
  @obj __manifest__API_CACHE
}

# The lock recording <latest>, with the stable at 0.65.0.
write_record() {
  releases__record__set_latest "$1" "$WORK"
  releases__record__set_stable 0.65.0 "$WORK"
}

# A landing on the trunk: one commit changing a file that is no version
# file, as a merge changes the tree, pushed to origin.
land() {
  echo "$1" >> "$WORK/file"
  git_w add file
  git_w commit -q -m "merge: $1"
  git_w push -q origin main
}

# A tag on origin's main made by another run, from a clone of its own.
other_run_tags() {
  git clone -q "$ORIGIN" "$BATS_TEST_TMPDIR/other"
  git -C "$BATS_TEST_TMPDIR/other" -c user.email=o@o -c user.name=o -c tag.gpgSign=false tag -a -m "$1" "$1"
  git -C "$BATS_TEST_TMPDIR/other" push -q origin "refs/tags/$1"
  rm -rf "$BATS_TEST_TMPDIR/other"
}

origin_tags() {
  git ls-remote --tags "$ORIGIN" | sed 's|.*refs/tags/||' | grep -v '\^{}$' | sort
}

@test "releases__land__manifest_version: the version the lock names, and a refusal naming anything but a version and dev" {
  run releases__land__manifest_version
  assert_success
  assert_output "0.67.0"

  write_record 0.66.0-dev.102
  run releases__land__manifest_version
  assert_failure
  assert_output --partial "the trunk's lock holds 0.66.0-dev.102"

  write_record 0.67.0-alpha
  run releases__land__manifest_version
  assert_failure
  assert_output --partial "the version and dev alone, 0.67.0-dev"

  write_record 0.67.0
  run releases__land__manifest_version
  assert_failure
  assert_output --partial "the trunk's lock holds 0.67.0;"
}

@test "releases__land__manifest_version: a repository writing the increment format has no trunk name to hold" {
  json_file_without "$WORK/manifest.json" "$WORK/m.json" version-format
  mv "$WORK/m.json" "$WORK/manifest.json"
  @obj __manifest__API_CACHE

  run releases__land__manifest_version
  assert_failure
  assert_output --partial "increment does not answer trunk"
}

@test "releases__land__earned_version: the last stable moved at the reviews' level, from 0.0.0 when no stable was cut" {
  run releases__land__earned_version
  assert_success
  assert_output "0.0.1"

  git_w tag 0.65.0 HEAD~1
  REVIEWS='[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["type/feature"]},{"iid":2,"merged_at":"2026-02-02T00:00:00Z","labels":["type/fix"]}]'
  run releases__land__earned_version
  assert_success
  assert_output "0.66.0"

  REVIEWS='[{"iid":3,"merged_at":"2026-02-03T00:00:00Z","labels":["type/fix"]}]'
  run releases__land__earned_version
  assert_output "0.65.1"
}

@test "releases__land__earned_version: the window opens at the stable's tag, and a forge that cannot be asked fails it" {
  git_w tag v0.65.0 HEAD~1
  forge__merged_reviews_since() { printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/since"; printf '[]\n'; }
  run releases__land__earned_version
  assert_success
  assert_equal "$(cat "$BATS_TEST_TMPDIR/since")" "$(git_w for-each-ref --format='%(creatordate:iso-strict)' refs/tags/v0.65.0)"

  forge__merged_reviews_since() { return 1; }
  run releases__land__earned_version
  assert_failure
}

@test "releases__land__version: the lock's version, or the earned one when it is higher, said in the log" {
  run --separate-stderr releases__land__version
  assert_success
  assert_output "0.67.0"

  write_record 0.65.1-dev
  git_w tag 0.65.0 HEAD~1
  REVIEWS='[{"iid":1,"merged_at":"2026-02-01T00:00:00Z","labels":["type/feature"]}]'
  run --separate-stderr releases__land__version
  assert_success
  assert_output "0.66.0"
  assert_equal "$(printf '%s' "$stderr" | grep -c 'earn 0.66.0, past the 0.65.1')" 1
}

@test "releases__release_land: two landings in a row tag dev.N and dev.N+1 on their merge commits, with no commit between them" {
  land one
  run --separate-stderr releases__release_land
  assert_success
  assert_output "0.67.0-1.dev"

  land two
  run --separate-stderr releases__release_land
  assert_success
  assert_output "0.67.0-2.dev"

  assert_equal "$(origin_tags)" "0.67.0-1.dev
0.67.0-2.dev"
  assert_equal "$(git ls-remote "$ORIGIN" refs/tags/0.67.0-2.dev^{} | cut -f1)" "$(git_w rev-parse main)"
  assert_equal "$(git ls-remote "$ORIGIN" refs/tags/0.67.0-1.dev^{} | cut -f1)" "$(git_w rev-parse main~1)"
  assert_equal "$(git_w rev-list --count origin/main)" 4
}

@test "releases__release_land: a counter another run took between the read and the push is retried past, and both tags stand" {
  land one
  git__remotes__fetch_tags() {
    git -C "$WORK" fetch --quiet --tags "$1" || return 1
    if [ ! -f "$BATS_TEST_TMPDIR/raced" ]; then
      : > "$BATS_TEST_TMPDIR/raced"
      other_run_tags 0.67.0-1.dev
    fi
  }

  run --separate-stderr releases__release_land
  assert_success
  assert_output "0.67.0-2.dev"
  assert_equal "$(printf '%s' "$stderr" | grep -c 'another run took the name')" 1
  assert_equal "$(origin_tags)" "0.67.0-1.dev
0.67.0-2.dev"
}

@test "releases__release_land: a push refused every time fails naming the version, and leaves no tag in the clone" {
  land one
  git__push_tag() { return 1; }
  export RELEASE_PUSH_ATTEMPTS=2

  run releases__release_land
  assert_failure
  assert_output --partial "refused 2 times over"
  assert_equal "$(git_w tag -l '0.67.0-*')" ""
  assert_equal "$(origin_tags)" ""
}

@test "releases__release_land: a landing check C refuses earns no tag" {
  land one
  releases__tested__assert() { error "check C: refused"; return 1; }

  run releases__release_land
  assert_failure
  assert_output --partial "check C: refused"
  assert_equal "$(origin_tags)" ""
}

@test "releases__release_land: a lock holding a tag's name is refused before anything is tagged" {
  write_record 0.66.0-dev.102
  land one

  run releases__release_land
  assert_failure
  assert_output --partial "the trunk's lock holds 0.66.0-dev.102"
  assert_equal "$(origin_tags)" ""
}
