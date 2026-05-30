#!/usr/bin/env bash

:<<'DOC'
Local git repository helpers for shallow fetch and diff operations.

Uses PROJ (or GIT_REPO) as the repository root and GIT_REMOTE (default origin)
for fetch operations.
DOC

function __git_api__repo() {
  printf '%s\n' "${GIT_REPO:-${PROJ:-.}}"
}

:<<'DOC'
Returns 0 when ref resolves to a commit object.

Usage: git_ref_exists <ref>
DOC
function git_ref_exists() {
  local ref="$1"
  git -C "$(__git_api__repo)" cat-file -e "${ref}^{commit}" 2>/dev/null
}

:<<'DOC'
Fetch refs needed for a three-dot diff without cloning full history. Prefers
--shallow-since (override with SHELLOPS_DIFF_SINCE or the since argument);
falls back to a depth-1 fetch of base when it is still missing.

Usage: git_ensure_refs_for_diff <base-ref> <head-ref> [since]
DOC
function git_ensure_refs_for_diff() {
  local base="$1" head="$2"
  local since="${3:-${SHELLOPS_DIFF_SINCE:-90.days.ago}}"
  local repo remote
  repo="$(__git_api__repo)"
  remote="${GIT_REMOTE:-origin}"

  git_ref_exists "$base" && git_ref_exists "$head" && return 0

  git -C "$repo" fetch --quiet --shallow-since="$since" "$remote" "$base" "$head" 2>/dev/null || true

  if ! git_ref_exists "$base"; then
    git -C "$repo" fetch --quiet --depth=1 "$remote" "$base"
  fi
}

:<<'DOC'
List paths changed on the head side since base diverged (three-dot diff).

Usage: git_diff_name_only <base-ref> <head-ref>
DOC
function git_diff_name_only() {
  local base="$1" head="$2"
  git -C "$(__git_api__repo)" diff --name-only "${base}...${head}"
}

:<<'DOC'
Print the first line of path at ref (for shebang checks on deleted files).

Usage: git_show_first_line <ref> <path>
DOC
function git_show_first_line() {
  local ref="$1" path="$2"
  git -C "$(__git_api__repo)" show "${ref}:${path}" 2>/dev/null | head -n1
}

:<<'DOC'
Print submodule paths declared in .gitmodules.

Usage: git_submodule_paths
DOC
function git_submodule_paths() {
  local repo modules
  repo="$(__git_api__repo)"
  modules="$repo/.gitmodules"
  [[ -f "$modules" ]] || return 0
  git -C "$repo" config --file "$modules" --get-regexp 'submodule\..*\.path' \
    | awk '{print $2}'
}
