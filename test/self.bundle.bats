#!/usr/bin/env bats
# lib/self/bundle: a tree packs to one POSIX shell program, its files in path
# order and the same bytes twice over; a file holding the heredoc delimiter
# is refused naming it; running the bundle through the module writes the
# tree back, with nothing an earlier unpack wrote; and the two owners' trees
# are laid down when missing or older than their bundles, and left alone
# otherwise.

setup() {
  load helpers/setup.bash
  TREE="$BATS_TEST_TMPDIR/tree"
  OUT="$BATS_TEST_TMPDIR/out"
  BUNDLE="$BATS_TEST_TMPDIR/@"
  OWNER="$BATS_TEST_TMPDIR/owner"
}

# Writes stdin to <path> under TREE.
tree_file() {
  mkdir -p "$(dirname "$TREE/$1")"
  cat > "$TREE/$1"
}

# Three files whose names sort in neither the order they are written nor
# the order of their directories.
sample_tree() {
  printf 'zed\n' | tree_file lib/zed.sh
  printf 'greet\n' | tree_file lib/greet.sh
  printf 'top\n' | tree_file about.sh
}

# An owner carrying the sample tree as its bundle.
sample_owner() {
  sample_tree
  mkdir -p "$OWNER/.ops"
  self__bundle__pack "$TREE" > "$OWNER/.ops/@"
}

# Runs the module's two-owner entrypoint <fn> with OWNER as both owners.
as_owner() {
  SHELLOPS_DIR="$OWNER" PROJ="$OWNER" "$@"
}

@test "self__bundle__files: names every file under the tree, relative to it, in LC_ALL=C order" {
  sample_tree

  run self__bundle__files "$TREE"
  assert_success
  assert_line --index 0 "about.sh"
  assert_line --index 1 "lib/greet.sh"
  assert_line --index 2 "lib/zed.sh"
}

@test "self__bundle__pack: carries each file in path order with its directory once, nothing else, and packs the same bytes twice over" {
  sample_tree

  self__bundle__pack "$TREE" > "$BUNDLE"
  run grep -n "^mkdir -p \|^__self__bundle__write '" "$BUNDLE"
  assert_line --index 0 "1:mkdir -p '.'"
  assert_line --index 1 --partial "__self__bundle__write 'about.sh'"
  assert_line --index 2 --partial "mkdir -p 'lib'"
  assert_line --index 3 --partial "__self__bundle__write 'lib/greet.sh'"
  assert_line --index 4 --partial "__self__bundle__write 'lib/zed.sh'"
  run grep -c '^mkdir -p' "$BUNDLE"
  assert_output "2"

  self__bundle__pack "$TREE" > "$BATS_TEST_TMPDIR/again"
  run cmp "$BUNDLE" "$BATS_TEST_TMPDIR/again"
  assert_success
}

@test "self__bundle__pack: refuses a file holding the heredoc delimiter as a line of its own, naming the file and the delimiter, and packs nothing" {
  printf 'fine\n' | tree_file lib/greet.sh
  printf 'before\n__OPS_BUNDLE__\nafter\n' | tree_file lib/rude.sh

  run self__bundle__pack "$TREE"
  assert_failure
  assert_output --partial "__OPS_BUNDLE__"
  assert_output --partial "lib/rude.sh"
  refute_output --partial "lib/greet.sh"
  refute_output --partial "mkdir"
}

@test "self__bundle__unpack: writes back the tree that was packed, file for file, each closing on one newline" {
  sample_tree
  printf 'no closing newline' | tree_file lib/bare.sh
  printf 'blank line kept\n\nlast\n' | tree_file lib/gaps.sh
  self__bundle__pack "$TREE" > "$BUNDLE"

  self__bundle__unpack "$BUNDLE" "$OUT"
  assert_equal "$(self__bundle__files "$OUT")" "$(self__bundle__files "$TREE")"
  assert_equal "$(cat "$OUT/lib/greet.sh")" "greet"
  assert_equal "$(cat "$OUT/about.sh")" "top"
  run cmp "$OUT/lib/gaps.sh" "$TREE/lib/gaps.sh"
  assert_success
  run tail -c 1 "$OUT/lib/bare.sh"
  assert_output ""
}

@test "self__bundle__unpack: leaves nothing an earlier unpack wrote, and a bundle that dies leaves the tree as it was" {
  sample_tree
  self__bundle__pack "$TREE" > "$BUNDLE"
  self__bundle__unpack "$BUNDLE" "$OUT"

  rm "$TREE/lib/zed.sh"
  self__bundle__pack "$TREE" > "$BUNDLE"
  self__bundle__unpack "$BUNDLE" "$OUT"
  assert [ ! -e "$OUT/lib/zed.sh" ]
  assert [ -f "$OUT/lib/greet.sh" ]

  printf 'false\n' > "$BATS_TEST_TMPDIR/dying"
  run self__bundle__unpack "$BATS_TEST_TMPDIR/dying" "$OUT"
  assert_failure
  assert_output --partial "did not unpack"
  assert [ -f "$OUT/lib/greet.sh" ]
  assert [ ! -e "$OUT.$$" ]
}

@test "self__bundle__refresh: lays an owner's tree down from its bundle whether or not one stands, and an owner with no bundle is left alone" {
  sample_owner

  as_owner self__bundle__refresh
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  rm "$OWNER/.ops/__compiled__/lib/greet.sh"
  as_owner self__bundle__refresh
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  __bare="$BATS_TEST_TMPDIR/bare"
  mkdir -p "$__bare"
  SHELLOPS_DIR="$__bare" PROJ="$__bare" run self__bundle__refresh
  assert_success
  assert [ ! -e "$__bare/.ops/__compiled__" ]
}

@test "self__bundle__ensure: unpacks when an owner's tree is missing or older than its bundle, and leaves a tree that is newer alone" {
  sample_owner

  as_owner self__bundle__ensure
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  rm "$OWNER/.ops/__compiled__/lib/greet.sh"
  as_owner self__bundle__ensure
  assert [ ! -e "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  touch -t 200001010000 "$OWNER/.ops/__compiled__"
  as_owner self__bundle__ensure
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  SHELLOPS_DIR="$BATS_TEST_TMPDIR/nowhere" PROJ="$BATS_TEST_TMPDIR/nowhere" run self__bundle__ensure
  assert_success
}

@test "self__bundle__ensure: the project's tree is laid down beside shellops's when the two owners differ" {
  sample_owner
  __project="$BATS_TEST_TMPDIR/project"
  mkdir -p "$__project/.ops"
  printf 'mine\n' | tree_file lib/mine.sh
  self__bundle__pack "$TREE" > "$__project/.ops/@"

  SHELLOPS_DIR="$OWNER" PROJ="$__project" self__bundle__ensure
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]
  assert [ -f "$__project/.ops/__compiled__/lib/mine.sh" ]
}
