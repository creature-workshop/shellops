#!/usr/bin/env bats
# Covers areas__config_at_ref (lib/areas/at_ref.sh): the testing config read at
# an earlier commit of the repository the working tree resolves it in.
#
# Each case builds a throwaway repository and points PROJ at it, which is both
# where the config path is resolved and which repository git reads.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/areas/at_ref.sh"

  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.email test@test.local
  git -C "$REPO" config user.name Test
  export PROJ="$REPO"
}

# Writes $2 to $1 in the repository and commits it; prints the commit.
commit_file() {
  printf '%s\n' "$2" > "$REPO/$1"
  git -C "$REPO" add "$1"
  git -C "$REPO" commit -q -m "write $1"
  git -C "$REPO" rev-parse HEAD
}

@test "areas__config_at_ref: reads a sibling testmap as it stood at the ref" {
  commit_file manifest.json '{"org":"test"}' > /dev/null
  base="$(commit_file testmap.json '{"areas":{"alpha":{"source":"lib/alpha"}}}')"
  commit_file testmap.json '{"areas":{"alpha":{"source":"lib/alpha"},"beta":{"source":"lib/beta"}}}' > /dev/null

  run areas__config_at_ref "$base"
  assert_success
  assert_struct '{"areas":{"alpha":{"source":"lib/alpha"}}}'
}

@test "areas__config_at_ref: reads an inline manifest block as it stood at the ref" {
  base="$(commit_file manifest.json '{"testing":{"areas":{"alpha":{"source":"lib/alpha"}}}}')"
  commit_file manifest.json '{"testing":{"areas":{"alpha":{"source":"lib/alpha"},"beta":{"source":"lib/beta"}}}}' > /dev/null

  run areas__config_at_ref "$base"
  assert_success
  assert_struct '{"areas":{"alpha":{"source":"lib/alpha"}}}'
}

@test "areas__config_at_ref: null when the config file did not exist at the ref" {
  base="$(commit_file manifest.json '{"org":"test"}')"
  commit_file testmap.json '{"areas":{"alpha":{"source":"lib/alpha"}}}' > /dev/null

  run areas__config_at_ref "$base"
  assert_success
  assert_output 'null'
}

@test "areas__config_at_ref: null when the manifest at the ref carried no inline block" {
  base="$(commit_file manifest.json '{"org":"test"}')"
  commit_file manifest.json '{"testing":{"areas":{"alpha":{"source":"lib/alpha"}}}}' > /dev/null

  run areas__config_at_ref "$base"
  assert_success
  assert_output 'null'
}

@test "areas__config_at_ref: null when the file at the ref does not parse" {
  commit_file manifest.json '{"org":"test"}' > /dev/null
  base="$(commit_file testmap.json 'not json')"
  commit_file testmap.json '{"areas":{"alpha":{"source":"lib/alpha"}}}' > /dev/null

  run areas__config_at_ref "$base"
  assert_success
  assert_output 'null'
}

@test "areas__config_at_ref: null when the working tree resolves no config" {
  base="$(commit_file manifest.json '{"org":"test"}')"

  run areas__config_at_ref "$base"
  assert_success
  assert_output 'null'
}
