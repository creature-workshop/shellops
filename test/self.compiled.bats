#!/usr/bin/env bats
# lib/self/compiled: an owner's compiled tree is derived from its sources
# and linked into its cache by the sources' key; asked again at the same
# key, nothing is laid down; a changed index gets a new entry and the old
# one is pruned; a source edited in place and not staged is compiled again;
# an entry the cache already holds is linked without
# compiling; an owner with no index compiles once, unkeyed, and one with
# nothing to compile gets no tree; two shells asking at once end with one
# tree; a rebuild compiles afresh; and a checkout carrying the boot modules,
# shell-logs, the strata tree, .envrc and its boot loads the struct scalars,
# the first shell deriving the tree.

setup() {
  load helpers/setup.bash
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER/lib"
  git -C "$OWNER" init --quiet
  TREE="$OWNER/.ops/__compiled__"
  CACHE="$OWNER/.ops/cache/compiled"
}

# Writes stdin to <path> under OWNER, tracked.
tracked() {
  mkdir -p "$(dirname "$OWNER/$1")"
  cat > "$OWNER/$1"
  git -C "$OWNER" add "$1"
}

greet_module() {
  printf '#!/bin/sh\n\nhello() {\n  printf "hello\\n"\n}\n'
}

# The key of OWNER's sources.
owner_key() {
  compile__key "$OWNER"
  printf '%s\n' "$__compile__key__key"
}

# Runs the ensure with OWNER as the project.
as_project() {
  PROJ="$OWNER" "$@"
}

# Copies into <dir> what a shell needs to boot from .envrc: the modules .envrc
# sources and the ones they import, and the two awk programs the compiler
# runs. The rest of lib is not part of the boot, so a change to it does not
# concern this test.
copy_boot_modules() {
  __copy_boot_modules__dir="$1"
  mkdir -p "$__copy_boot_modules__dir/lib"
  for __copy_boot_modules__module in \
    stdout import.api.sh self compile git structs string kinds args os; do
    cp -R "$SHELLOPS_DIR/lib/$__copy_boot_modules__module" \
      "$__copy_boot_modules__dir/lib/$__copy_boot_modules__module"
  done
}

@test "self__compiled__ensure: an owner whose key has no tree compiles one into the cache under the key and links it; asked again at that key, nothing is laid down" {
  greet_module | tracked lib/greet.sh

  run as_project self__compiled__ensure
  assert_success
  assert_output ""
  assert [ -L "$TREE" ]
  assert_equal "$(readlink "$TREE")" "cache/compiled/$(owner_key)"
  assert [ -f "$TREE/lib/greet.tree.json" ]

  touch "$CACHE/$(owner_key)/marker"
  run as_project self__compiled__ensure
  assert_success
  assert_output ""
  assert [ -f "$TREE/marker" ]
}

@test "self__compiled__ensure: a changed index gets a new entry and the old one is pruned, and an entry the cache already holds is linked without compiling" {
  greet_module | tracked lib/greet.sh
  as_project self__compiled__ensure 2>/dev/null
  __first="$(owner_key)"

  greet_module | tracked lib/later.sh
  as_project self__compiled__ensure 2>/dev/null
  assert [ "$(owner_key)" != "$__first" ]
  assert [ -f "$TREE/lib/later.tree.json" ]
  assert [ ! -e "$CACHE/$__first" ]
  assert_equal "$(find "$CACHE" -mindepth 1 -maxdepth 1 | wc -l)" 1

  greet_module | tracked lib/third.sh
  mkdir -p "$CACHE/$(owner_key)"
  touch "$CACHE/$(owner_key)/held"
  run as_project self__compiled__ensure
  assert_success
  assert [ -f "$TREE/held" ]
  assert [ ! -e "$TREE/lib/third.tree.json" ]
}

@test "self__compiled__ensure: a type plugin edited in place and not staged is lowered again, and once the edit is undone the tree is the one from before it" {
  tracked lib/types/celsius.type.op.sh < "$SHELLOPS_DIR/test/fixtures/types/celsius.type.op.sh"
  as_project self__compiled__ensure 2>/dev/null
  __first="$(owner_key)"
  refute grep -q 'edited in place' "$TREE/lib/types/celsius.type.sh"

  printf '# edited in place\n' >> "$OWNER/lib/types/celsius.type.op.sh"
  run as_project self__compiled__ensure
  assert_success
  assert [ "$(owner_key)" != "$__first" ]
  assert_equal "$(readlink "$TREE")" "cache/compiled/$(owner_key)"
  assert grep -q 'edited in place' "$TREE/lib/types/celsius.type.sh"

  git -C "$OWNER" checkout --quiet -- lib/types/celsius.type.op.sh
  as_project self__compiled__ensure 2>/dev/null
  assert_equal "$(owner_key)" "$__first"
  refute grep -q 'edited in place' "$TREE/lib/types/celsius.type.sh"
}

@test "self__compiled__ensure: an owner in no repository compiles once, unkeyed, and keeps that tree; one whose index holds nothing to compile gets no tree; one in a repository git cannot read is left as it stands" {
  __plain="$BATS_TEST_TMPDIR/plain"
  mkdir -p "$__plain/lib"
  greet_module > "$__plain/lib/greet.sh"
  PROJ="$__plain" self__compiled__ensure 2>/dev/null
  assert_equal "$(readlink "$__plain/.ops/__compiled__")" "cache/compiled/unkeyed"
  assert [ -f "$__plain/.ops/__compiled__/lib/greet.tree.json" ]
  touch "$__plain/.ops/cache/compiled/unkeyed/marker"
  PROJ="$__plain" self__compiled__ensure
  assert [ -f "$__plain/.ops/__compiled__/marker" ]

  printf 'not compiled\n' | tracked lib/x.runner.op.sh
  run as_project self__compiled__ensure
  assert_success
  assert_output ""
  assert [ ! -e "$TREE" ]
  assert [ ! -e "$CACHE" ]

  __bare="$BATS_TEST_TMPDIR/bare"
  mkdir -p "$__bare/lib"
  printf 'not compiled\n' > "$__bare/lib/x.runner.op.sh"
  PROJ="$__bare" self__compiled__ensure
  assert [ ! -e "$__bare/.ops" ]

  greet_module | tracked lib/greet.sh
  mkdir -p "$BATS_TEST_TMPDIR/nogit"
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/nogit/git"
  chmod +x "$BATS_TEST_TMPDIR/nogit/git"
  PATH="$BATS_TEST_TMPDIR/nogit:$PATH" run as_project self__compiled__ensure
  assert_success
  assert_output ""
  assert [ ! -e "$TREE" ]
  assert [ ! -e "$CACHE" ]

  __inside="$OWNER/inside"
  mkdir -p "$__inside/lib"
  greet_module > "$__inside/lib/greet.sh"
  PROJ="$__inside" self__compiled__ensure
  assert [ ! -e "$__inside/.ops" ]
}

# Asks the ensure from a shell of its own, as two shells at once do, since
# a subshell shares its parent's pid and so its scratch names.
ensure_in_own_shell() {
  bash -c 'source "$SHELLOPS_DIR/.envrc" && PROJ="$1" self__compiled__ensure' ensure "$OWNER" 2>/dev/null
}

@test "self__compiled__ensure: two shells asking at once each end with one whole tree, one entry and no leftovers" {
  greet_module | tracked lib/greet.sh

  ensure_in_own_shell &
  __first=$!
  ensure_in_own_shell &
  __second=$!
  # The two pids, not a bare wait: under a per-test timeout bats keeps a
  # watchdog running as a child of this shell, and a bare wait would wait
  # for it as well.
  wait "$__first" "$__second"

  assert [ -f "$TREE/lib/greet.tree.json" ]
  assert_equal "$(ls "$CACHE")" "$(owner_key)"
}

@test "self__compiled__rebuild: compiles afresh for the current key in place of the entry that stood, and removes the tree when nothing is left to compile" {
  greet_module | tracked lib/greet.sh
  as_project self__compiled__ensure 2>/dev/null
  touch "$CACHE/$(owner_key)/stale"

  run as_project self__compiled__rebuild "$OWNER"
  assert_success
  assert [ -f "$TREE/lib/greet.tree.json" ]
  assert [ ! -e "$TREE/stale" ]
  assert_equal "$(ls "$CACHE")" "$(owner_key)"

  rm "$OWNER/lib/greet.sh"
  git -C "$OWNER" rm -q --cached lib/greet.sh
  run as_project self__compiled__rebuild "$OWNER"
  assert_success
  assert [ ! -e "$TREE" ]
}

# Copies the strata tree this checkout runs on into <dir>'s cache, where
# .envrc looks for it first, so the fixture boots without an origin to fetch
# strata from, as a checkout that has booted once does.
copy_strata_tree() {
  mkdir -p "$1/.ops/cache"
  cp -R "$SHELLOPS_DIR/.ops/cache/strata" "$1/.ops/cache/strata"
}

@test "a checkout carrying the boot modules, shell-logs, the strata tree, .envrc and its boot loads the struct scalars: the first shell derives the tree" {
  __copy="$BATS_TEST_TMPDIR/checkout"
  mkdir -p "$__copy/.ops" "$__copy/shell"
  cp "$SHELLOPS_DIR/.envrc" "$__copy/.envrc"
  cp "$SHELLOPS_DIR/.ops/boot" "$__copy/.ops/boot"
  copy_boot_modules "$__copy"
  copy_strata_tree "$__copy"
  cp -R "$SHELLOPS_DIR/shell/.logs" "$__copy/shell/.logs"
  git -C "$__copy" init --quiet
  git -C "$__copy" add lib

  run env -u PROJ bash -c ". '$__copy/.envrc' && @int 3 && @types types && println \"\$types\""
  assert_success
  assert_line --index 0 "3"
  assert_equal "$(json_of "$(printf '%s\n' "$output" | tail -n +2)")" '["bool","int","number","string"]'
  refute_output --partial "ERROR"
  assert [ -L "$__copy/.ops/__compiled__" ]
  assert [ -f "$__copy/.ops/__compiled__/lib/structs/types/int.type.sh" ]
}

@test "the tree's lowered types are POSIX: each parses under sh and every function name is a plain identifier" {
  command -v dash >/dev/null 2>&1 || skip "dash is not installed"
  self__compiled__ensure
  for __f in "$SHELLOPS_DIR"/.ops/__compiled__/lib/structs/types/*.type.sh; do
    run dash -n "$__f"
    assert_success
    run grep -E '^@[A-Za-z_]+\(\)' "$__f"
    assert_failure
  done
}
