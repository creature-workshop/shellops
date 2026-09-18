#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/lower.sh"

: <<'DOC'
The compile step: every library module has its compiled copy under the
owner's .ops/__compiled__/, the tree import resolves through (ADR 000013,
ADR 000033). A type plugin, <name>.type.op.sh, is lowered to its plain
functions; every other module gets a shim, one line sourcing the module
through its owner, until the engine compiles it. A plugin of another kind
gets nothing: its kind loads it. The paths here are relative to PROJ, and
the compiled path of a source comes from the importer's placement, so the
two never disagree on where the tree is.

  compile__compiled_path lib/structs/types/int.type.op.sh
    ->  .ops/__compiled__/lib/structs/types/int.type.sh
  compile__compiled_path lib/git/api.sh
    ->  .ops/__compiled__/lib/git/api.sh
DOC

# What a source under lib/ is to the compile.
@enum __compile__KIND TYPE PLUGIN MODULE

__compile__TEMPLATE="$SHELLOPS_DIR/lib/compile/shim.sh.template"

: <<'DOC'
Prints what the source <file> is to the compile: the enum's TYPE for a
type plugin, PLUGIN for a plugin of another kind, MODULE for any other
library file.
DOC
compile__source_kind() {
  case "$1" in
    *.type.op.sh) printf '%s\n' "$__compile__KIND_TYPE" ;;
    *.op.sh) printf '%s\n' "$__compile__KIND_PLUGIN" ;;
    *) printf '%s\n' "$__compile__KIND_MODULE" ;;
  esac
}

: <<'DOC'
Prints every source git tracks under PROJ/lib that the compile writes a
copy for, one per line: the modules and the type plugins, never a plugin of
another kind and never a test fixture, which a suite lowers for itself.
DOC
compile__sources() {
  # structs-lint: allow -- a filter over the index's paths, not a value's spelling
  git_tracked_files "$PROJ" | grep '^lib/.*\.sh$' | grep -v '\.op\.sh$'
  # structs-lint: allow -- the same filter, for the type plugins
  git_tracked_files "$PROJ" | grep '^lib/.*\.type\.op\.sh$' || true
}

: <<'DOC'
Prints the path, relative to PROJ, the compiled copy of the source <file>
is written to: where the importer places it, with .op.sh as .sh for a type
plugin.
DOC
compile__compiled_path() {
  case "$(compile__source_kind "$1")" in
    "$__compile__KIND_TYPE") import_compiled_path "$PROJ/${1%.op.sh}.sh" ;;
    *) import_compiled_path "$PROJ/$1" ;;
  esac
  printf '%s\n' "${__import_compiled_path__path#"$PROJ"/}"
}

: <<'DOC'
Prints the compiled copy of the source <file>: the lowered form of a type
plugin, failing with the lowering's diagnostics when it does not lower, or
the shim of a module.
DOC
compile__compiled_text() {
  case "$(compile__source_kind "$1")" in
    "$__compile__KIND_TYPE") kinds_lower type "$(compile__plugin_name "$1")" "$(@type_roles)" "$(@type_required)" "$1" ;;
    *) compile__shim "$1" ;;
  esac
}

: <<'DOC'
Prints the plugin name <file> carries: its filename without the directory
and the .type.op.sh suffix.
DOC
compile__plugin_name() {
  __compile__plugin_name__base="${1##*/}"
  printf '%s\n' "${__compile__plugin_name__base%.type.op.sh}"
}

: <<'DOC'
Prints the shim for the module <file>, the template shim.sh.template with
the module, its owner's variable and its reason for staying a shim filled
in; the reason line goes when the module gives none.

  compile__shim lib/git/api.sh
    ->  . "$SHELLOPS_DIR/lib/git/api.sh", under the generated header
DOC
compile__shim() {
  __compile__shim__reason="$(compile__shim_reason "$1")"
  if [ -n "$__compile__shim__reason" ]; then
    sed \
      -e "s|{{MODULE}}|$1|g" \
      -e "s|\${OWNER}|\$$(compile__owner_variable)|" \
      -e "s|^{{REASON}}\$|$__compile__shim__reason|" \
      "$__compile__TEMPLATE"
  else
    sed \
      -e "s|{{MODULE}}|$1|g" \
      -e "s|\${OWNER}|\$$(compile__owner_variable)|" \
      -e '/^{{REASON}}$/d' \
      "$__compile__TEMPLATE"
  fi
}

: <<'DOC'
Prints the module <file>'s '# shim: <reason>' line when it has one.
DOC
compile__shim_reason() {
  grep -m1 '^# shim: .' "$1" || true
}

: <<'DOC'
Prints the name of the variable a shim sources its module through:
SHELLOPS_DIR when PROJ is the shellops tree itself, PROJ otherwise, so the
shim holds wherever the tree is checked out.
DOC
compile__owner_variable() {
  if [ "$PROJ" = "$SHELLOPS_DIR" ]; then
    printf 'SHELLOPS_DIR\n'
  else
    printf 'PROJ\n'
  fi
}

: <<'DOC'
Prints true when the module <file> says why it stays a shim, false when it
does not; a type plugin is never a shim and prints true.
DOC
compile__shim_is_marked() {
  case "$(compile__source_kind "$1")" in
    "$__compile__KIND_TYPE") @true ;;
    *) @succeeds grep -q '^# shim: .' "$1" ;;
  esac
}

: <<'DOC'
Prints every module among the lines of <files> that would be an unmarked
shim, one per line.
DOC
compile__unmarked_shims() {
  while IFS= read -r __compile__unmarked_shims__file; do
    [ -n "$__compile__unmarked_shims__file" ] || continue
    if @is_false "$(compile__shim_is_marked "$__compile__unmarked_shims__file")"; then
      printf '%s\n' "$__compile__unmarked_shims__file"
    fi
  done <<EOF
$1
EOF
}

: <<'DOC'
Writes the compiled copy of the source <file> under the compiled tree,
naming the file it wrote. Fails when the source does not compile.
DOC
compile__write() {
  __compile__write__out="$(compile__compiled_path "$1")"
  __compile__write__text="$(compile__compiled_text "$1")" || return 1
  mkdir -p "$(dirname "$__compile__write__out")"
  printf '%s\n' "$__compile__write__text" > "$__compile__write__out"
  log "compiled $1 -> $__compile__write__out"
}

: <<'DOC'
Fails naming the compiled copy of the source <file> when it is missing or
differs from what the source compiles to now.
DOC
compile__check() {
  __compile__check__out="$(compile__compiled_path "$1")"
  __compile__check__text="$(compile__compiled_text "$1")" || return 1
  if [ ! -f "$__compile__check__out" ]; then
    error "not compiled: $__compile__check__out (run ops compile)"
    return 1
  fi
  if [ "$__compile__check__text" != "$(cat "$__compile__check__out")" ]; then
    error "stale: $__compile__check__out differs from what $1 compiles to (run ops compile)"
    return 1
  fi
}

: <<'DOC'
Prints every file under the compiled tree's lib/ whose source is gone, one
per line: a module with no lib/ file of that path, or a lowered type with
no plugin.
DOC
compile__left_behind() {
  __compile__left_behind__root="$(compile__compiled_lib)"
  [ -d "$__compile__left_behind__root" ] || return 0
  find "$__compile__left_behind__root" -type f -name '*.sh' | while IFS= read -r __compile__left_behind__file; do
    if [ -z "$(compile__source_of "$__compile__left_behind__file")" ]; then
      printf '%s\n' "$__compile__left_behind__file"
    fi
  done
}

: <<'DOC'
Prints the compiled tree's lib/, relative to PROJ, where the importer
places it: .ops/__compiled__/lib.
DOC
compile__compiled_lib() {
  import_compiled_path "$PROJ/lib/"
  __compile__compiled_lib__dir="${__import_compiled_path__path#"$PROJ"/}"
  printf '%s\n' "${__compile__compiled_lib__dir%/}"
}

: <<'DOC'
Prints the source the compiled copy <file> was written from, when it still
exists: the module at the same path, or the type plugin a .type.sh lowers.
DOC
compile__source_of() {
  __compile__source_of__rel="lib/${1#"$(compile__compiled_lib)"/}"
  if [ -f "$__compile__source_of__rel" ]; then
    printf '%s\n' "$__compile__source_of__rel"
    return 0
  fi
  case "$__compile__source_of__rel" in
    *.type.sh)
      if [ -f "${__compile__source_of__rel%.sh}.op.sh" ]; then
        printf '%s\n' "${__compile__source_of__rel%.sh}.op.sh"
      fi
      ;;
  esac
}

: <<'DOC'
Removes every compiled copy whose source is gone, naming each.
DOC
compile__remove_left_behind() {
  __compile__remove_left_behind__gone="$(compile__left_behind)"
  @defined "$__compile__remove_left_behind__gone" || return 0
  while IFS= read -r __compile__remove_left_behind__file; do
    [ -n "$__compile__remove_left_behind__file" ] || continue
    rm -f "$__compile__remove_left_behind__file"
    log "removed $__compile__remove_left_behind__file: its source is gone"
  done <<EOF
$__compile__remove_left_behind__gone
EOF
}

: <<'DOC'
Fails naming each compiled copy whose source is gone.
DOC
compile__check_left_behind() {
  __compile__check_left_behind__gone="$(compile__left_behind)"
  @defined "$__compile__check_left_behind__gone" || return 0
  error "left behind, their sources gone (run ops compile):"
  log "$__compile__check_left_behind__gone"
  return 1
}
