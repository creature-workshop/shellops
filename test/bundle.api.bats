#!/usr/bin/env bats
# lib/bundle: a tree packs to one POSIX shell program, its files in path
# order and the same bytes twice over; a file holding the heredoc delimiter
# is refused naming it; running the bundle writes the tree back, with
# nothing an earlier unpack wrote; a bundle of an unknown format is refused
# naming both formats; and an owner's tree is laid down when missing or
# older than its bundle, and left alone otherwise.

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
  bundle__pack "$TREE" > "$OWNER/.ops/@"
}

@test "bundle__files: names every file under the tree, relative to it, in LC_ALL=C order" {
  sample_tree

  run bundle__files "$TREE"
  assert_success
  assert_line --index 0 "about.sh"
  assert_line --index 1 "lib/greet.sh"
  assert_line --index 2 "lib/zed.sh"
}

@test "bundle__pack: opens on the format line and the writer, carries each file in path order with its directory once, and packs the same bytes twice over" {
  sample_tree

  bundle__pack "$TREE" > "$BUNDLE"
  run head -n 1 "$BUNDLE"
  assert_output "# ops bundle 1"
  run grep -c '^__bundle__write() {$' "$BUNDLE"
  assert_output "1"

  run grep -n "^mkdir -p \|^__bundle__write '" "$BUNDLE"
  assert_line --index 0 --partial "mkdir -p '.'"
  assert_line --index 1 --partial "__bundle__write 'about.sh'"
  assert_line --index 2 --partial "mkdir -p 'lib'"
  assert_line --index 3 --partial "__bundle__write 'lib/greet.sh'"
  assert_line --index 4 --partial "__bundle__write 'lib/zed.sh'"

  bundle__pack "$TREE" > "$BATS_TEST_TMPDIR/again"
  run cmp "$BUNDLE" "$BATS_TEST_TMPDIR/again"
  assert_success
}

@test "bundle__pack: refuses a file holding the heredoc delimiter as a line of its own, naming the file and the delimiter, and packs nothing" {
  printf 'fine\n' | tree_file lib/greet.sh
  printf 'before\n__OPS_BUNDLE__\nafter\n' | tree_file lib/rude.sh

  run bundle__pack "$TREE"
  assert_failure
  assert_output --partial "__OPS_BUNDLE__"
  assert_output --partial "lib/rude.sh"
  refute_output --partial "lib/greet.sh"
  refute_output --partial "# ops bundle"
}

@test "bundle__unpack: writes back the tree that was packed, file for file, each closing on one newline" {
  sample_tree
  printf 'no closing newline' | tree_file lib/bare.sh
  printf 'blank line kept\n\nlast\n' | tree_file lib/gaps.sh
  bundle__pack "$TREE" > "$BUNDLE"

  bundle__unpack "$BUNDLE" "$OUT"
  assert_equal "$(bundle__files "$OUT")" "$(bundle__files "$TREE")"
  assert_equal "$(cat "$OUT/lib/greet.sh")" "greet"
  assert_equal "$(cat "$OUT/about.sh")" "top"
  run cmp "$OUT/lib/gaps.sh" "$TREE/lib/gaps.sh"
  assert_success
  run tail -c 1 "$OUT/lib/bare.sh"
  assert_output ""
}

@test "bundle__unpack: leaves nothing an earlier unpack wrote, and a bundle that dies leaves the tree as it was" {
  sample_tree
  bundle__pack "$TREE" > "$BUNDLE"
  bundle__unpack "$BUNDLE" "$OUT"

  rm "$TREE/lib/zed.sh"
  bundle__pack "$TREE" > "$BUNDLE"
  bundle__unpack "$BUNDLE" "$OUT"
  assert [ ! -e "$OUT/lib/zed.sh" ]
  assert [ -f "$OUT/lib/greet.sh" ]

  printf '# ops bundle 1\nfalse\n' > "$BATS_TEST_TMPDIR/dying"
  run bundle__unpack "$BATS_TEST_TMPDIR/dying" "$OUT"
  assert_failure
  assert_output --partial "did not unpack"
  assert [ -f "$OUT/lib/greet.sh" ]
  assert [ ! -e "$OUT.$$" ]
}

@test "bundle__format and bundle__unpack: a bundle of an unknown format is refused naming both formats, and one with no format line says so" {
  sample_tree
  bundle__pack "$TREE" > "$BUNDLE"
  assert_equal "$(bundle__format "$BUNDLE")" "1"

  printf '# ops bundle 99\n' > "$BATS_TEST_TMPDIR/future"
  assert_equal "$(bundle__format "$BATS_TEST_TMPDIR/future")" "99"
  run bundle__unpack "$BATS_TEST_TMPDIR/future" "$OUT"
  assert_failure
  assert_output --partial "bundle format 99"
  assert_output --partial "reads format 1"
  assert [ ! -e "$OUT" ]

  printf 'mkdir -p lib\n' > "$BATS_TEST_TMPDIR/stray"
  assert_equal "$(bundle__format "$BATS_TEST_TMPDIR/stray")" ""
  run bundle__unpack "$BATS_TEST_TMPDIR/stray" "$OUT"
  assert_failure
  assert_output --partial "opens on no bundle format line"
  assert [ ! -e "$OUT" ]
}

@test "bundle__unpack_owner: lays the owner's tree down from its bundle, and an owner with no bundle is left alone" {
  sample_owner

  bundle__unpack_owner "$OWNER"
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  __bare="$BATS_TEST_TMPDIR/bare"
  mkdir -p "$__bare"
  run bundle__unpack_owner "$__bare"
  assert_success
  assert [ ! -e "$__bare/.ops/__compiled__" ]
}

@test "bundle__ensure: unpacks when the tree is missing or older than the bundle, and leaves a tree that is newer alone" {
  sample_owner

  bundle__ensure "$OWNER"
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  rm "$OWNER/.ops/__compiled__/lib/greet.sh"
  bundle__ensure "$OWNER"
  assert [ ! -e "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  touch -t 200001010000 "$OWNER/.ops/__compiled__"
  bundle__ensure "$OWNER"
  assert [ -f "$OWNER/.ops/__compiled__/lib/greet.sh" ]

  run bundle__ensure "$BATS_TEST_TMPDIR/nowhere"
  assert_success
}
