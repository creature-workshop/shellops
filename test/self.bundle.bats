#!/usr/bin/env bats
# lib/self/bundle: a tree packs to one POSIX shell program, its files in path
# order, and bakes to the same compressed bytes twice over, under every awk;
# the packer and unpacker round-trip any text, past the table's size; a file
# holding the heredoc delimiter is refused naming it; running the bundle
# through the module writes the tree back, with nothing an earlier unpack
# wrote and whole under a race; what is not a bundle is refused naming it;
# and the two owners' trees are laid down when missing or older than their
# bundles, left alone otherwise, and shellops's own is required.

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
  self__bundle__bake "$TREE" "$OWNER/.ops/@"
}

# Runs the module's two-owner entrypoint with OWNER as both owners.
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

@test "self__bundle__pack and self__bundle__bake: the program carries each file in path order with its directory once and nothing else, and bakes to the same compressed bytes twice over, under busybox awk too" {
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

  self__bundle__bake "$TREE" "$BATS_TEST_TMPDIR/baked"
  self__bundle__bake "$TREE" "$BATS_TEST_TMPDIR/again"
  run cmp "$BATS_TEST_TMPDIR/baked" "$BATS_TEST_TMPDIR/again"
  assert_success
  assert_equal "$(__self__bundle__expand < "$BATS_TEST_TMPDIR/baked")" "$(cat "$BUNDLE")"

  command -v busybox >/dev/null 2>&1 || skip "busybox is not installed"
  LC_ALL=C busybox awk -f "$SHELLOPS_DIR/lib/self/bundle/codes.awk" -f "$SHELLOPS_DIR/lib/self/bundle/pack.awk" < "$BUNDLE" > "$BATS_TEST_TMPDIR/busybox"
  run cmp "$BATS_TEST_TMPDIR/baked" "$BATS_TEST_TMPDIR/busybox"
  assert_success
}

@test "__self__bundle__compress and __self__bundle__expand: any text round-trips byte for byte, past the table's size, and a compressed bundle is smaller than its text" {
  awk 'BEGIN { srand(7); for (i = 0; i < 40000; i++) { printf "%c", 32 + int(rand() * 95); if (i % 70 == 69) { printf "\n" } } printf "\n" }' > "$BATS_TEST_TMPDIR/text"
  cat "$SHELLOPS_DIR/lib/self/bundle.sh" "$SHELLOPS_DIR/lib/structs/api.sh" >> "$BATS_TEST_TMPDIR/text"
  printf 'tab\there\n  leading and trailing  \n\n\nblank lines\n' >> "$BATS_TEST_TMPDIR/text"

  __self__bundle__compress < "$BATS_TEST_TMPDIR/text" > "$BATS_TEST_TMPDIR/codes"
  run grep -c 'EA' "$BATS_TEST_TMPDIR/codes"
  assert_success
  __self__bundle__expand < "$BATS_TEST_TMPDIR/codes" > "$BATS_TEST_TMPDIR/back"
  run cmp "$BATS_TEST_TMPDIR/text" "$BATS_TEST_TMPDIR/back"
  assert_success

  __self__bundle__compress < "$SHELLOPS_DIR/lib/structs/api.sh" > "$BATS_TEST_TMPDIR/api.codes"
  assert [ "$(wc -c < "$BATS_TEST_TMPDIR/api.codes")" -lt "$(wc -c < "$SHELLOPS_DIR/lib/structs/api.sh")" ]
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

  run self__bundle__bake "$TREE" "$BUNDLE"
  assert_failure
  assert [ ! -e "$BUNDLE" ]
}

@test "self__bundle__unpack: writes back the tree that was packed, file for file, each closing on one newline" {
  sample_tree
  printf 'no closing newline' | tree_file lib/bare.sh
  printf 'blank line kept\n\nlast\n' | tree_file lib/gaps.sh
  self__bundle__bake "$TREE" "$BUNDLE"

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
  self__bundle__bake "$TREE" "$BUNDLE"
  self__bundle__unpack "$BUNDLE" "$OUT"

  rm "$TREE/lib/zed.sh"
  self__bundle__bake "$TREE" "$BUNDLE"
  self__bundle__unpack "$BUNDLE" "$OUT"
  assert [ ! -e "$OUT/lib/zed.sh" ]
  assert [ -f "$OUT/lib/greet.sh" ]

  printf 'false\n' | __self__bundle__compress > "$BATS_TEST_TMPDIR/dying"
  run self__bundle__unpack "$BATS_TEST_TMPDIR/dying" "$OUT"
  assert_failure
  assert_output --partial "did not unpack"
  assert [ -f "$OUT/lib/greet.sh" ]
  assert [ ! -e "$OUT.$$" ]
  assert [ ! -e "$OUT.$$.sh" ]

  printf 'mkdir -p lib\n' > "$BATS_TEST_TMPDIR/plain"
  run self__bundle__unpack "$BATS_TEST_TMPDIR/plain" "$OUT"
  assert_failure
  assert_output --partial "is not a bundle"
  assert [ -f "$OUT/lib/greet.sh" ]
}

# Unpacks <bundle> into <dir> from a shell of its own, as two shells at
# once do, since a subshell shares its parent's pid and so its scratch names.
unpack_in_own_shell() {
  bash -c 'source "$SHELLOPS_DIR/.envrc" && import "$SHELLOPS_DIR/lib/self/bundle.sh" && self__bundle__unpack "$1" "$2"' unpack "$1" "$2"
}

@test "self__bundle__unpack: two shells unpacking the same bundle at once each end with one whole tree and no leftovers" {
  sample_tree
  self__bundle__bake "$TREE" "$BUNDLE"

  unpack_in_own_shell "$BUNDLE" "$OUT" &
  unpack_in_own_shell "$BUNDLE" "$OUT" &
  wait

  assert_equal "$(self__bundle__files "$OUT")" "$(self__bundle__files "$TREE")"
  run find "$BATS_TEST_TMPDIR" -maxdepth 1 -name 'out.*'
  assert_output ""
}

@test "self__bundle__ensure: unpacks when an owner's tree is missing or older than its bundle, and leaves a tree that is newer alone" {
  sample_owner

  as_owner self__bundle__ensure
  assert [ -f "$OWNER/.ops/__unp@cked__/lib/greet.sh" ]

  rm "$OWNER/.ops/__unp@cked__/lib/greet.sh"
  as_owner self__bundle__ensure
  assert [ ! -e "$OWNER/.ops/__unp@cked__/lib/greet.sh" ]

  touch -t 200001010000 "$OWNER/.ops/__unp@cked__"
  as_owner self__bundle__ensure
  assert [ -f "$OWNER/.ops/__unp@cked__/lib/greet.sh" ]

  SHELLOPS_DIR="$BATS_TEST_TMPDIR/nowhere" PROJ="$BATS_TEST_TMPDIR/nowhere" run self__bundle__ensure
  assert_failure
  assert_output --partial "shellops carries no bundle at $BATS_TEST_TMPDIR/nowhere/.ops/@"
  assert_output --partial "git checkout -- .ops/@"
}

@test "self__bundle__ensure: the project's tree is laid down beside shellops's when the two owners differ, and a project with no bundle is left alone" {
  sample_owner
  __project="$BATS_TEST_TMPDIR/project"
  mkdir -p "$__project/.ops"
  printf 'mine\n' | tree_file lib/mine.sh
  self__bundle__bake "$TREE" "$__project/.ops/@"

  SHELLOPS_DIR="$OWNER" PROJ="$__project" self__bundle__ensure
  assert [ -f "$OWNER/.ops/__unp@cked__/lib/greet.sh" ]
  assert [ -f "$__project/.ops/__unp@cked__/lib/mine.sh" ]

  __bare="$BATS_TEST_TMPDIR/bare"
  mkdir -p "$__bare"
  SHELLOPS_DIR="$OWNER" PROJ="$__bare" run self__bundle__ensure
  assert_success
  assert [ ! -e "$__bare/.ops" ]
}

@test "a checkout carrying the bundle alone loads the struct scalars: the first shell lays the tree down" {
  __copy="$BATS_TEST_TMPDIR/checkout"
  mkdir -p "$__copy/.ops"
  cp "$SHELLOPS_DIR/.envrc" "$__copy/.envrc"
  cp "$SHELLOPS_DIR/.ops/@" "$__copy/.ops/@"
  cp -R "$SHELLOPS_DIR/lib" "$__copy/lib"

  run env -u PROJ bash -c ". '$__copy/.envrc' && @int 3 && @types"
  assert_success
  assert_line --index 0 "3"
  assert_line --index 1 '["bool","int","number","string"]'
  assert [ -f "$__copy/.ops/__unp@cked__/lib/structs/types/int.type.sh" ]
}
