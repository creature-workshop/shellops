#!/usr/bin/env bats

# Dealing a suite's test files to the parallel jobs of one CI job
# (lib/testing/shard.sh).

setup() {
  load helpers/setup.bash
  load helpers/structs.bash

  import "$SHELLOPS_DIR/lib/testing/shard.sh"
  unset CI_NODE_INDEX CI_NODE_TOTAL
}

@test "shard: the one shard outside a parallel job" {
  run testing__shard
  assert_success
  assert_struct '{"index":1,"total":1}'
}

@test "shard: the place GitLab gives a parallel job" {
  CI_NODE_INDEX=2 CI_NODE_TOTAL=4 run testing__shard
  assert_success
  assert_struct '{"index":2,"total":4}'
}

@test "is_partial: false for the one shard, true for one of several" {
  run testing__shard__is_partial
  assert_success
  assert_output false

  CI_NODE_INDEX=1 CI_NODE_TOTAL=2 run testing__shard__is_partial
  assert_success
  assert_output true
}

@test "label: the index over the total" {
  run testing__shard__label
  assert_success
  assert_output "1/1"

  CI_NODE_INDEX=2 CI_NODE_TOTAL=4 run testing__shard__label
  assert_success
  assert_output "2/4"
}

@test "files: the one shard takes every file, sorted" {
  run testing__shard__files "$(printf 'c\na\nb\n')"
  assert_success
  assert_output "$(printf 'a\nb\nc')"
}

@test "files: several shards deal the sorted files round-robin, and together take all of them" {
  CI_NODE_INDEX=1 CI_NODE_TOTAL=3 run testing__shard__files "$(printf 'e\nd\nc\nb\na\n')"
  assert_success
  assert_output "$(printf 'a\nd')"

  CI_NODE_INDEX=2 CI_NODE_TOTAL=3 run testing__shard__files "$(printf 'e\nd\nc\nb\na\n')"
  assert_success
  assert_output "$(printf 'b\ne')"

  CI_NODE_INDEX=3 CI_NODE_TOTAL=3 run testing__shard__files "$(printf 'e\nd\nc\nb\na\n')"
  assert_success
  assert_output "c"
}

@test "files: a shard beyond the files takes none, and empty lines belong to no shard" {
  CI_NODE_INDEX=3 CI_NODE_TOTAL=3 run testing__shard__files "$(printf 'a\n\nb\n')"
  assert_success
  assert_output ""

  run testing__shard__files ""
  assert_success
  assert_output ""
}
