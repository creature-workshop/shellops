# shellcheck shell=bash

# --- Helpers ---

__shellops_interpreter__snap() {
  declare -F | awk '{print $3}'
}

# Print the function names present in <after> but not <before> -- the set a
# source added. One grep over the whole before-list, not one per name: the
# loader runs this for every file, so the naive per-name scan was O(n^2) forks.
__shellops_interpreter__discover_new() {
  local before="$1"
  local after="$2"

  [[ -z "$after" ]] && return 0
  [[ -z "$before" ]] && { printf '%s\n' "$after"; return 0; }

  grep -vxF -f <(printf '%s\n' "$before") <(printf '%s\n' "$after") || true
}

# --- load_ops framework ---

# Re-home a discovered contract function under a collision-free mangled name and
# point its dispatch key at it. Functions are global, so the eval'd copy outlives
# this call; the original @-prefixed name is unset to keep it out of scope.
__shellops_interpreter__bind_contract_fn() {
  local fn="$1"
  local mangled="$2"
  local dispatch_key="$3"

  eval "$(declare -f "$fn" | sed "1s/.*/${mangled} ()/")"
  __dispatch["$dispatch_key"]="$mangled"
  unset -f "$fn"
}

# Register an operation under its fully-qualified registry name.
#
#   interpreter_load_op <fqn> <outer-fn>
#
# <fqn>      the path-derived registry name (e.g. git.current-branch). Discovery
#            composes it from the module path + filename stem and passes it in;
#            interpreter_load_op no longer infers the name from the outer function.
#            The dispatch mangling (prefix below) consumes this full dotted FQN, so
#            mangled inner names stay collision-free across modules
#            (git.current-branch → __op__git__current_branch__do).
# <outer-fn> the module-relative outer function to invoke (e.g.
#            @operation.current-branch). Its inner declaration names only the
#            LOCAL op; the namespace is supplied by the path, not the function
#            name.
interpreter_load_op() {
  local fqn="$1"
  local outer="$2"
  local name="$fqn"
  local before
  local after
  local new_fns
  local contracts=""
  local prefix="${name//\./__}"
  local fn

  __cur_op="$name"
  __phase="register"
  before=$(__shellops_interpreter__snap)
  "$outer"
  after=$(__shellops_interpreter__snap)
  new_fns=$(__shellops_interpreter__discover_new "$before" "$after")

  while IFS= read -r fn; do
    [[ -z "$fn" ]] && continue
    case "$fn" in
      @do|@undo|@is-done) ;;
      *) continue ;;
    esac

    local cname="${fn#@}"
    __shellops_interpreter__bind_contract_fn "$fn" "__op__${prefix}__${cname//-/_}" "${name}.${cname}"
    contracts+="${cname} "
  done <<< "$new_fns"

  __reg_contracts["$name"]="$contracts"
  __cur_op=""
  __phase=""
}

# Register a type. Module types are namespaced like ops: the FQN is
# <module-path-dotted>.<local-name>, derived from the folder and passed in by
# discovery. <fqn> defaults to the bare local name (top-level / inline use).
#
#   interpreter_load_type <outer-fn> [<fqn>]
interpreter_load_type() {
  local outer="$1"
  local local_name="${outer#@type.}"
  local name="${2:-$local_name}"
  local before
  local after
  local new_fns
  local prefix="type__${name//[.-]/_}"
  local fn
  local is_fn=""
  local default_fn=""
  local contracts=""

  __cur_op="type:$name"
  __phase="register"
  before=$(__shellops_interpreter__snap)
  "$outer"
  after=$(__shellops_interpreter__snap)
  new_fns=$(__shellops_interpreter__discover_new "$before" "$after")

  while IFS= read -r fn; do
    [[ -z "$fn" ]] && continue
    case "$fn" in
      @is|@default) ;;
      *) continue ;;
    esac

    local cname="${fn#@}"
    local mangled="__${prefix}__${cname//-/_}"
    __shellops_interpreter__bind_contract_fn "$fn" "$mangled" "type:${name}.${cname}"
    contracts+="${cname} "
    if [[ "$cname" == "is" ]]; then
      is_fn="$mangled"
    else
      default_fn="$mangled"
    fi
  done <<< "$new_fns"

  [[ -n "$is_fn" ]] && __shellops_interpreter__type_register "$name" "$is_fn" "$default_fn"

  __reg_contracts["type:$name"]="$contracts"
  __cur_op=""
  __phase=""
}

# --- Path-based op discovery ---
#
# The fully-qualified registry name of an op is DERIVED FROM ITS PATH, not from
# the inner function name. The handle path mirrors the filesystem under the ops
# root, with '/' becoming '.'. This is the bash interpreter's half of the model
# documented in planning/docs/stdlib-modules.md; the engine's @use resolution is
# the other half and uses the same path<->handle mapping.

# Compose an op's FQN from its path relative to <root>:
#   <root>/git/current-branch.op.sh  ->  git.current-branch
#   <root>/deploy.op.sh              ->  deploy   (top-level, single segment)
__shellops_interpreter__ops_fqn_for_path() {
  local root="$1"
  local file="$2"
  local rel="${file#"$root"/}"
  local stem="${rel%.op.sh}"

  printf '%s\n' "${stem//\//.}"
}

# Compose a module type's FQN from its module path + local name. The module is
# the folder under <root>; the file stem is irrelevant (a type's FQN does not
# depend on which .op.sh file declares it). A top-level type file yields a bare
# name.
#   <root>/cloud/types.op.sh  @type.datacenter  ->  cloud.datacenter
#   <root>/foo.op.sh          @type.bar         ->  bar
__shellops_interpreter__type_fqn_for_path() {
  local root="$1"
  local file="$2"
  local local_name="${3#@type.}"
  local rel="${file#"$root"/}"
  local dir="${rel%/*}"

  if [[ "$dir" == "$rel" ]]; then
    printf '%s\n' "$local_name"
    return 0
  fi

  printf '%s\n' "${dir//\//.}.${local_name}"
}

# Discover and load every *.op.sh beneath <root>. Two passes, so types register
# before any op body references them:
#   pass 1  source each file; register @type.* under its path-derived FQN
#   pass 2  load @operation.* under its path-derived FQN
# Discovery is path-based (globs *.op.sh, not api.sh-gated) -- see
# stdlib-modules.md for how this relates to the api.sh module marker in lib/.
#
# <kind> routes discovered types: "builtin" (the global builtins/ tree) records
# them as primitives; the default ("module", e.g. lib/) keeps them as module
# types. Op authoring and FQN derivation are identical either way.
# Pass-1 classification of one freshly-sourced op file: register every @type.* it
# declared under its path-derived FQN (recording builtin types when <kind> is
# "builtin"), and report via exit status whether the file also declared an
# @operation.* (exit 0) so the caller can queue it for pass-2 op loading.
__shellops_interpreter__register_file_types() {
  local root="$1"
  local file="$2"
  local kind="$3"
  local new_fns="$4"
  local fn type_fqn
  local saw_op=1

  while IFS= read -r fn; do
    case "$fn" in
      @type.*)
        type_fqn=$(__shellops_interpreter__type_fqn_for_path "$root" "$file" "$fn")
        interpreter_load_type "$fn" "$type_fqn"
        [[ "$kind" == builtin ]] && __reg_builtin_types["$type_fqn"]=1
        ;;
      @operation.*) saw_op=0 ;;
    esac
  done <<< "$new_fns"

  return "$saw_op"
}

interpreter_load_ops_tree() {
  local root="$1"
  local kind="${2:-module}"
  local file
  local before
  local after
  local new_fns
  local op_files=()

  while IFS= read -r file; do
    [[ -z "$file" ]] && continue

    before=$(__shellops_interpreter__snap)
    # shellcheck disable=SC1090
    source "$file"
    after=$(__shellops_interpreter__snap)
    new_fns=$(__shellops_interpreter__discover_new "$before" "$after")

    if __shellops_interpreter__register_file_types "$root" "$file" "$kind" "$new_fns"; then
      op_files+=("$file")
    fi
  done < <(find "$root" -name '*.op.sh' | sort)

  for file in ${op_files[@]+"${op_files[@]}"}; do
    local fqn stem outer
    fqn=$(__shellops_interpreter__ops_fqn_for_path "$root" "$file")
    stem="${file##*/}"
    outer="@operation.${stem%.op.sh}"
    interpreter_load_op "$fqn" "$outer"
  done
}
