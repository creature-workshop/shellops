#!/usr/bin/env bats
# lib/tags: the tag type, a release tag's name the versions grammar reads,
# and the readers over one: its version, its tier, its count and whether it
# is on a given tier.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/tags/api.sh"
}

@test "@tag: a release name makes one in either format, v-prefixed or bare; a stranger and no name are refused" {
  assert_equal "$(@tag 0.67.0-1.alpha)" '"0.67.0-1.alpha"'
  assert_equal "$(@tag 0.66.0-dev.137)" '"0.66.0-dev.137"'
  assert_equal "$(@tag v1.2.3)" '"v1.2.3"'

  run @tag latest
  assert_failure
  assert_output --partial "@tag: not of type tag: latest"

  run @tag
  assert_failure
}

@test "@is_tag: a wrapped release name is one; a bare name and a wrapped stranger are not" {
  @wrap release 0.67.0-1.alpha
  run @is_tag "$release"
  assert_success
  run @is_tag 0.67.0-1.alpha
  assert_failure
  @wrap latest latest
  run @is_tag "$latest"
  assert_failure
}

@test "tags__version: the version alone, whatever tier and count follow it and whether a v leads it" {
  assert_equal "$(tags__version "$(@tag 0.67.0-1.alpha)")" 0.67.0
  assert_equal "$(tags__version "$(@tag 0.66.0-dev.137)")" 0.66.0
  assert_equal "$(tags__version "$(@tag v1.2.3)")" 1.2.3
}

@test "tags__tier, tags__count: the tier and its count in the counter and the increment formats; a tier alone has no count" {
  assert_equal "$(tags__tier "$(@tag 0.67.0-1.alpha)")" alpha
  assert_equal "$(tags__count "$(@tag 0.67.0-1.alpha)")" 1
  assert_equal "$(tags__tier "$(@tag 0.66.0-dev.137)")" dev
  assert_equal "$(tags__count "$(@tag 0.66.0-dev.137)")" 137
  assert_equal "$(tags__tier "$(@tag 0.67.0-dev)")" dev
  assert_equal "$(tags__count "$(@tag 0.67.0-dev)")" ""
}

@test "tags__tier, tags__count: a clean version is on no tier and has no count" {
  assert_equal "$(tags__tier "$(@tag 1.2.3)")" ""
  assert_equal "$(tags__count "$(@tag 1.2.3)")" ""
}

@test "tags__on_tier: true on the tier named in either format, false on another tier and on a clean version" {
  assert_equal "$(tags__on_tier "$(@tag 0.66.0-dev.137)" dev)" true
  assert_equal "$(tags__on_tier "$(@tag 0.67.0-dev)" dev)" true
  assert_equal "$(tags__on_tier "$(@tag 0.67.0-1.alpha)" alpha)" true
  assert_equal "$(tags__on_tier "$(@tag 0.67.0-1.alpha)" dev)" false
  assert_equal "$(tags__on_tier "$(@tag 1.2.3)" rc)" false
}
