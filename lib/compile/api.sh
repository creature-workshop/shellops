#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/lower.sh" \
  "$SHELLOPS_DIR/lib/opx/seed.sh" \
  "$SHELLOPS_DIR/lib/self/boot.sh" \
  "$SHELLOPS_DIR/lib/self/bundle.sh" \
  "$SHELLOPS_DIR/lib/compile/tree.sh"

: <<'MODULE'
The compile step: the type plugins git tracks under PROJ/lib, lowered to
their plain functions in a work tree, and every library module's tree
beside them, packed as PROJ's bundle, .ops/@, the one file the importer's
tree is unpacked from (ADR 000038). A type plugin, <name>.type.op.sh,
lowers to its path with .op.sh as .sh. A module compiles to its tree, the
document help and the reference render from, and is still imported from its
source until the engine compiles it. A plugin of another kind compiles to
nothing: its kind loads it. Beside them the bundle carries the owner's
seed, the number its OPX ids are drawn from, minted by the first compile
and carried by every one after, so a compile never changes an id (ADR
000035). A source path here is relative to PROJ, and a compiled path is
relative to the tree, the way the bundle carries it and the importer places
it.

  compile__compiled_path lib/structs/types/int.type.op.sh
    ->  lib/structs/types/int.type.sh
  compile__tree_path lib/git/api.sh
    ->  lib/git/api.tree.json
MODULE

# CONST: What a source under lib/ is to the compile.
@enum __compile__KIND TYPE PLUGIN MODULE

: <<'PUB_FUN'
Prints what the source <file> is to the compile: the enum's TYPE for a
type plugin, PLUGIN for a plugin of another kind, MODULE for any other
library file.
PUB_FUN
compile__source_kind() {
  case "$1" in
    *.type.op.sh) printf '%s\n' "$__compile__KIND_TYPE" ;;
    *.op.sh) printf '%s\n' "$__compile__KIND_PLUGIN" ;;
    *) printf '%s\n' "$__compile__KIND_MODULE" ;;
  esac
}

: <<'PUB_FUN'
Prints every source git tracks under PROJ/lib that the compile writes a
copy for, one per line: the modules and the type plugins, never a plugin of
another kind and never a test fixture, which a suite lowers for itself.
PUB_FUN
compile__sources() {
  # structs-lint: allow -- a filter over the index's paths, not a value's spelling
  git__tracked_files "$PROJ" | grep '^lib/.*\.sh$' | grep -v '\.op\.sh$'
  # structs-lint: allow -- the same filter, for the type plugins
  git__tracked_files "$PROJ" | grep '^lib/.*\.type\.op\.sh$' || true
}

: <<'PUB_FUN'
Prints the path, relative to the compiled tree, the type plugin <file>
lowers to: its own path with .op.sh as .sh. A module's path is itself, the
prefix compile__tree_path turns into the tree.
PUB_FUN
compile__compiled_path() {
  case "$1" in
    *.op.sh) printf '%s\n' "${1%.op.sh}.sh" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

: <<'PUB_FUN'
Prints the source the compiled copy <path> was written from: the type
plugin a .type.sh lowers, or the module a .tree.json is the tree of.

  compile__source_of lib/types/seconds.type.sh  ->  lib/types/seconds.type.op.sh
  compile__source_of lib/git/api.tree.json      ->  lib/git/api.sh
PUB_FUN
compile__source_of() {
  case "$1" in
    *.tree.json) printf '%s\n' "${1%.tree.json}.sh" ;;
    *) printf '%s\n' "${1%.sh}.op.sh" ;;
  esac
}

: <<'PUB_FUN'
Prints the lowered form of the type plugin <file>, failing with the
lowering's diagnostics when it does not lower.
PUB_FUN
compile__compiled_text() {
  kinds__lower type "$(compile__plugin_name "$1")" "$(@type_roles)" "$(@type_required)" "$1"
}

: <<'PUB_FUN'
Prints the plugin name <file> carries: its filename without the directory
and the .type.op.sh suffix.
PUB_FUN
compile__plugin_name() {
  __compile__plugin_name__base="${1##*/}"
  printf '%s\n' "${__compile__plugin_name__base%.type.op.sh}"
}

: <<'PUB_FUN'
Writes what the source <file> compiles to under the work tree <tree>,
naming the path it wrote. A type plugin lowers; a module writes its tree.
Fails when a type plugin does not lower.

Usage: compile__write <file> <tree>
PUB_FUN
compile__write() {
  case "$(compile__source_kind "$1")" in
    "$__compile__KIND_TYPE") compile__write_type "$1" "$2" ;;
    "$__compile__KIND_MODULE")
      if @is_true "$(compile__has_tree "$1")"; then
        compile__write_tree "$1" "$2"
      fi
      ;;
  esac
}

: <<'PUB_FUN'
Writes the lowered form of the type plugin <file> under the work tree
<tree>, naming the path it wrote. Fails when the plugin does not lower.

Usage: compile__write_type <file> <tree>
PUB_FUN
compile__write_type() {
  __compile__write_type__out="$(compile__compiled_path "$1")"
  __compile__write_type__text="$(compile__compiled_text "$1")" || return 1
  mkdir -p "$(dirname "$2/$__compile__write_type__out")"
  printf '%s\n' "$__compile__write_type__text" > "$2/$__compile__write_type__out"
  log "compiled $1 -> $__compile__write_type__out"
}

: <<'PUB_FUN'
Writes the tree of the module <file> under the work tree <tree>, naming
the path it wrote.

Usage: compile__write_tree <file> <tree>
PUB_FUN
compile__write_tree() {
  __compile__write_tree__out="$(compile__tree_path "$1")"
  mkdir -p "$(dirname "$2/$__compile__write_tree__out")"
  compile__tree_text "$1" > "$2/$__compile__write_tree__out"
  log "compiled $1 -> $__compile__write_tree__out"
}

: <<'PUB_FUN'
Prints the compiled tree's lib/, relative to PROJ: .ops/__unp@cked__/lib,
where the bundle unpacks library files and the trees sit.
PUB_FUN
compile__compiled_lib() {
  printf '%s\n' ".ops/__unp@cked__/lib"
}

: <<'PUB_FUN'
Sets __compile__bundle__file to PROJ's bundle: $PROJ/.ops/@.
PUB_FUN
compile__bundle() {
  self__bundle__path "$PROJ"
  __compile__bundle__file="$__self__bundle__path__file"  # private-name-check: allow -- self__bundle__path answers in this variable so nothing forks
}

: <<'PUB_FUN'
Unpacks PROJ's bundle into the directory <dir>, and leaves it empty when
PROJ carries no bundle.

Usage: compile__unpack_bundle <dir>
PUB_FUN
compile__unpack_bundle() {
  compile__bundle
  mkdir -p "$1"
  [ -f "$__compile__bundle__file" ] || return 0
  self__bundle__unpack "$__compile__bundle__file" "$1"
}

: <<'PUB_FUN'
Fills the work tree <tree> a bundle is packed from. With the newline-separated
<files>, the bundle's own tree with those sources compiled over it; with
none, every module and type plugin git tracks under PROJ/lib compiled into
an empty tree, so a source that is gone leaves it. Fails when any source
does not compile, after trying them all.

Usage: compile__stage <tree> <files>
PUB_FUN
compile__stage() {
  if @defined "$2"; then
    compile__unpack_bundle "$1"
    compile__each_source "$1" "$2"
  else
    mkdir -p "$1"
    compile__each_source "$1" "$(compile__sources)"
  fi
}

: <<'PUB_FUN'
Puts the owner's seed in the work tree <tree>: the one its boot carries
(ADR 000047), else the one the bundle carries, unpacked at <bundled>, or a
fresh one when neither carries any. A seed once minted is never minted
again, so the ids drawn from it last.

Usage: compile__seed <tree> <bundled>
PUB_FUN
compile__seed() {
  opx__seed__path "$2"
  __compile__seed__bundled="$__opx__seed__path__file"  # private-name-check: allow -- opx__seed__path answers in this variable so nothing forks
  opx__seed__path "$1"
  mkdir -p "$1"
  __compile__seed__booted="$(self__boot__doc_seed "$PROJ")"
  if @defined "$__compile__seed__booted"; then
    printf '%s\n' "$__compile__seed__booted" > "$__opx__seed__path__file"  # private-name-check: allow -- opx__seed__path answers in this variable so nothing forks
    return
  fi
  if [ -f "$__compile__seed__bundled" ]; then
    cp "$__compile__seed__bundled" "$__opx__seed__path__file"  # private-name-check: allow -- opx__seed__path answers in this variable so nothing forks
    return
  fi
  opx__seed__mint > "$__opx__seed__path__file"  # private-name-check: allow -- opx__seed__path answers in this variable so nothing forks
  log "minted the seed this owner's OPX ids are drawn from"
}

: <<'PUB_FUN'
Compiles each line of <files> into the work tree <tree>; fails when any
run fails, after running them all.

Usage: compile__each_source <tree> <files>
PUB_FUN
compile__each_source() {
  __compile__each_source__status=0
  while IFS= read -r __compile__each_source__file; do
    [ -n "$__compile__each_source__file" ] || continue
    compile__write "$__compile__each_source__file" "$1" || __compile__each_source__status=1
  done <<EOF
$2
EOF
  return "$__compile__each_source__status"
}

: <<'PUB_FUN'
Bakes the work tree <tree> as PROJ's bundle, naming it, unless the bundle
already carries that tree, unpacked at <bundled>, in which case nothing is
written, so a compile that changes nothing leaves the bundle's bytes and
its time alone. A tree with nothing in it removes the bundle instead, so an
owner with nothing to compile carries none.

Usage: compile__pack <tree> <bundled>
PUB_FUN
compile__pack() {
  compile__bundle
  if ! @defined "$(self__bundle__files "$1")"; then
    compile__remove_bundle
    return 0
  fi
  if [ -f "$__compile__bundle__file" ] && @is_false "$(compile__differs "$2" "$1")"; then
    log "ops compile: the bundle is current."
    return 0
  fi
  mkdir -p "$(dirname "$__compile__bundle__file")"
  self__bundle__bake "$1" "$__compile__bundle__file" || return 1
  log "packed ${__compile__bundle__file#"$PROJ"/}"
}

: <<'PUB_FUN'
Prints true when the trees <bundled> and <tree> differ in any path or any
file's bytes, false when they carry the same files.

Usage: compile__differs <bundled> <tree>
PUB_FUN
compile__differs() {
  while IFS= read -r __compile__differs__path; do
    [ -n "$__compile__differs__path" ] || continue
    if ! cmp -s "$1/$__compile__differs__path" "$2/$__compile__differs__path" 2>/dev/null; then
      @true
      return 0
    fi
  done <<EOF
$(compile__paths_of_either "$1" "$2")
EOF
  @false
}

: <<'PUB_FUN'
Removes PROJ's bundle when it carries one, saying so.
PUB_FUN
compile__remove_bundle() {
  compile__bundle
  [ -f "$__compile__bundle__file" ] || return 0
  rm -f "$__compile__bundle__file"
  log "removed ${__compile__bundle__file#"$PROJ"/}: no type plugin is left to carry"
}

: <<'PUB_FUN'
Puts the work tree <tree> in place as PROJ's compiled tree, where the
importer reads it, and leaves the bundle as it is.

Usage: compile__place <tree>
PUB_FUN
compile__place() {
  import__compiled_root "$PROJ"
  rm -rf "$__import__compiled_root__path"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
  mkdir -p "$(dirname "$__import__compiled_root__path")"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
  mv "$1" "$__import__compiled_root__path"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
  log "wrote ${__import__compiled_root__path#"$PROJ"/}; the bundle is as it was"  # private-name-check: allow -- import__compiled_root answers in this variable so nothing forks
}

: <<'PUB_FUN'
Fails naming each path the tree <bundled>, unpacked from PROJ's bundle, and
the fresh work tree <tree> disagree on: a path in the work tree alone is
not compiled, one in the bundle alone is left behind by a source that is
gone, and one in both that differs is stale. Every finding is named
before the verdict. A bundle that is missing while the work tree holds
anything fails naming the bundle itself, since that is what a deleted or
untracked .ops/@ looks like.

Usage: compile__check <bundled> <tree>
PUB_FUN
compile__check() {
  compile__bundle
  if [ ! -f "$__compile__bundle__file" ] && @defined "$(self__bundle__files "$2")"; then
    error "not compiled: ${__compile__bundle__file#"$PROJ"/} is missing; it is tracked, so 'git checkout -- .ops/@' restores it, and 'ops compile' rebuilds it"
    return 1
  fi
  __compile__check__status=0
  while IFS= read -r __compile__check__path; do
    [ -n "$__compile__check__path" ] || continue
    __compile__check_path "$1" "$2" "$__compile__check__path" || __compile__check__status=1
  done <<EOF
$(compile__paths_of_either "$1" "$2")
EOF
  return "$__compile__check__status"
}

: <<'PUB_FUN'
Prints every path under either tree, once each, in LC_ALL=C order.

Usage: compile__paths_of_either <a> <b>
PUB_FUN
compile__paths_of_either() {
  {
    self__bundle__files "$1"
    self__bundle__files "$2"
  } | LC_ALL=C sort -u
}

: <<'FUN'
Fails naming the path <path> when the trees <bundled> and <tree> disagree
on it, and says how.

Usage: __compile__check_path <bundled> <tree> <path>
FUN
__compile__check_path() {
  if [ ! -f "$1/$3" ]; then
    error "not compiled: $3 (run ops compile)"
    return 1
  fi
  if [ ! -f "$2/$3" ]; then
    error "left behind, its source gone: $3 (run ops compile)"
    return 1
  fi
  if ! cmp -s "$1/$3" "$2/$3"; then
    error "stale: $3 differs from what $(compile__source_of "$3") compiles to (run ops compile)"
    return 1
  fi
}
