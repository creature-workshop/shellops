#!/usr/bin/env bats
# Covers lib/git/attributes: .gitattributes read as rules, rules written back,
# the rule git-lfs sets on a tracked pattern, and the rules of a repository
# holding everything in LFS, which git itself is asked to read back.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/attributes/api.sh"

  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO"
}

@test "read: one rule per line in the file's order, the first word its pattern and the rest its attributes; a comment or a blank line is no rule" {
  printf '%s\n' '# tracked' '' '*.bin   filter=lfs  -text' '*.md text' > "$REPO/.gitattributes"

  rules="$(git__attributes__read "$REPO")"

  @len count "$rules"
  assert_equal "$count" 2
  @get pattern "$rules" '.[0].pattern'
  assert_equal "$pattern" '*.bin'
  @get attributes "$rules" '.[0].attributes'
  @join joined "$attributes" ' '
  assert_equal "$joined" 'filter=lfs -text'
  @get second_pattern "$rules" '.[1].pattern'
  assert_equal "$second_pattern" '*.md'
  @get second_attributes "$rules" '.[1].attributes'
  @join joined "$second_attributes" ' '
  assert_equal "$joined" text
}

@test "read: a pattern alone is a rule with no attribute, and a directory with no file has no rule" {
  @arr empty
  assert_equal "$(git__attributes__read "$REPO")" "$empty"

  printf '%s\n' '*.lock' > "$REPO/.gitattributes"
  rules="$(git__attributes__read "$REPO")"

  @get pattern "$rules" '.[0].pattern'
  assert_equal "$pattern" '*.lock'
  @get attributes "$rules" '.[0].attributes'
  @join joined "$attributes" ' '
  assert_equal "$joined" ""
}

@test "write: one line per rule spelled as git lfs track spells it, and read gives the same rules back" {
  rules="$(git__attributes__lfs_everything)"

  git__attributes__write "$REPO" "$rules"

  assert_equal "$(cat "$REPO/.gitattributes")" "$(printf '%s\n' '* filter=lfs diff=lfs merge=lfs -text' '.gitattributes !filter !diff !merge text')"
  assert_equal "$(git__attributes__read "$REPO")" "$rules"
}

@test "lfs_tracked: the four attributes git lfs track writes for a pattern" {
  rule="$(git__attributes__lfs_tracked '*.bin')"

  @get pattern "$rule" '.pattern'
  assert_equal "$pattern" '*.bin'
  @get attributes "$rule" '.attributes'
  @join joined "$attributes" ' '
  assert_equal "$joined" 'filter=lfs diff=lfs merge=lfs -text'
}

@test "lfs_everything: git reads every path as an LFS object and .gitattributes itself as plain text" {
  git init -q "$REPO"

  git__attributes__write "$REPO" "$(git__attributes__lfs_everything)"

  assert_equal "$(git -C "$REPO" check-attr filter -- data/a.bin)" "data/a.bin: filter: lfs"
  assert_equal "$(git -C "$REPO" check-attr filter text -- .gitattributes)" "$(printf '%s\n' '.gitattributes: filter: unspecified' '.gitattributes: text: set')"
}
