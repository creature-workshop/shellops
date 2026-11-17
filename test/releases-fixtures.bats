#!/usr/bin/env bats
# The releases fixture contract: the repository shape lib/releases/fixtures.sh
# stands up for a suite, the end of a certification attempt (ADR 000044).

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/fixtures.sh"

  REPO="$BATS_TEST_TMPDIR/repo"
}

@test "attempt_repo: the dev tag sits on a landing the trunk reaches, one landing back" {
  releases__fixture_attempt_repo "$REPO" 1.2.0-dev.9 1.2.0-rc.1 >/dev/null

  run git -C "$REPO" merge-base --is-ancestor 1.2.0-dev.9 main
  assert_success
  assert_equal "$(git -C "$REPO" rev-parse 1.2.0-dev.9)" "$(git -C "$REPO" rev-parse main^)"
  assert_equal "$(git -C "$REPO" log -1 --format=%s main)" "next landing"
}

@test "attempt_repo: every record sits off the trunk, on the landing, differing in the lock alone" {
  releases__fixture_attempt_repo "$REPO" 1.2.0-dev.9 1.2.0-alpha.1 1.2.0-rc.1 1.2.0 >/dev/null

  for tag in 1.2.0-alpha.1 1.2.0-rc.1 1.2.0; do
    run git -C "$REPO" merge-base --is-ancestor "$tag" main
    assert_failure
    assert_equal "$(git -C "$REPO" rev-parse "$tag^")" "$(git -C "$REPO" rev-parse 1.2.0-dev.9)"
    assert_equal "$(git -C "$REPO" diff --name-only "1.2.0-dev.9" "$tag")" ".ops/lock"
    @get latest "$(git -C "$REPO" show "$tag:.ops/lock")" '.release.latest'
    assert_equal "$latest" "$tag"
  done
}

@test "attempt_repo: a record carries the trailer a reader tells it by, and no branch reaches it" {
  releases__fixture_attempt_repo "$REPO" 1.2.0-dev.9 1.2.0-rc.1 >/dev/null

  assert_equal "$(git -C "$REPO" log -1 --format=%B 1.2.0-rc.1 | git interpret-trailers --parse)" "Release-Record: 1.2.0-rc.1"
  assert_equal "$(git -C "$REPO" branch -a --contains 1.2.0-rc.1)" ""
  assert_equal "$(git -C "$REPO" branch --show-current)" "main"
}

@test "attempt_repo: the tags' dates order as the commits were made, a minute apart" {
  releases__fixture_attempt_repo "$REPO" v1.2.0-dev.9 v1.2.0-rc.1 >/dev/null

  assert_equal "$(git -C "$REPO" log -1 --format=%cI v1.2.0-dev.9)" "2026-01-01T00:01:00+00:00"
  assert_equal "$(git -C "$REPO" log -1 --format=%cI v1.2.0-rc.1)" "2026-01-01T00:02:00+00:00"
  @get latest "$(git -C "$REPO" show v1.2.0-rc.1:.ops/lock)" '.release.latest'
  assert_equal "$latest" "1.2.0-rc.1"
}
