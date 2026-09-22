#!/usr/bin/env bash

:<<'DOC'
A PATH the test owns, with named commands missing from it.

A test that asserts what a helper does when a tool is absent has to make that
tool unreachable, and narrowing PATH to a fixed pair of directories does not:
the host decides what sits in /usr/bin, so a distro package puts the very tool
the test meant to hide back on the narrowed PATH and the premise collapses.

path_without builds a directory under $BATS_TEST_TMPDIR and symlinks into it
every command the current PATH offers except the ones it is asked to hide. The
absence then holds whatever the host has installed, while bats, the assertions
and the code under test keep every other tool they call:

  @test "..." {
    PATH="$(path_without cargo)"

    run cargo__workspace_root "$TEST_TMPDIR/Cargo.toml"
    assert_failure
  }

  path_without cargo  ->  /tmp/bats-run-XXXX/test/1/path-without

Assign it inside the test rather than in setup(): bats restores PATH for the
next test, and the directory dies with the temp dir.
DOC

# Print a directory holding a symlink to every command on PATH but $@.
path_without() {
  __path_without__bin="$BATS_TEST_TMPDIR/path-without"
  rm -rf "$__path_without__bin"
  mkdir -p "$__path_without__bin"

  __path_without__dirs="$(printf '%s' "$PATH" | tr ':' '\n')"
  while IFS= read -r __path_without__dir; do
    path_without_link_dir "$__path_without__dir" "$__path_without__bin" " $* "
  done <<EOF
$__path_without__dirs
EOF

  printf '%s\n' "$__path_without__bin"
}

# Symlink every command in directory $1 into $2, skipping the names listed in $3.
path_without_link_dir() {
  __path_without_link_dir__dir="$1"
  __path_without_link_dir__bin="$2"
  __path_without_link_dir__hidden="$3"

  [ -d "$__path_without_link_dir__dir" ] || return 0

  for __path_without_link_dir__entry in "$__path_without_link_dir__dir"/*; do
    [ -e "$__path_without_link_dir__entry" ] || continue

    __path_without_link_dir__name="${__path_without_link_dir__entry##*/}"
    if [ "$(path_without_hides \
      "$__path_without_link_dir__hidden" \
      "$__path_without_link_dir__name"
    )" = true ]; then
      continue
    fi

    [ -e "$__path_without_link_dir__bin/$__path_without_link_dir__name" ] && continue
    ln -s \
      "$__path_without_link_dir__entry" \
      "$__path_without_link_dir__bin/$__path_without_link_dir__name" \
      2>/dev/null \
      || true
  done
}

# Print true when the space-padded name list $1 holds the command name $2.
path_without_hides() {
  case "$1" in
    *" $2 "*) printf 'true\n' ;;
    *) printf 'false\n' ;;
  esac
}
