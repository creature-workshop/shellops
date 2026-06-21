#!/bin/sh

:<<'DOC'
Local git repository helpers for shallow fetch and diff operations.

Uses PROJ (or GIT_REPO) as the repository root and GIT_REMOTE (default origin)
for fetch operations.
DOC

__git_api__repo() {
  printf '%s\n' "${GIT_REPO:-${PROJ:-.}}"
}

:<<'DOC'
Returns 0 when ref resolves to a commit object.

Usage: git_ref_exists <ref>
DOC
git_ref_exists() {
  git -C "$(__git_api__repo)" cat-file -e "${1}^{commit}" 2>/dev/null
}

:<<'DOC'
ISO-8601 creation date of a tag (creatordate), or empty when the tag does not
exist.

Usage: git_tag_date <tag>   # git_tag_date v0.8.0 -> 2026-06-17T12:40:00+00:00
DOC
git_tag_date() {
  git -C "$(__git_api__repo)" for-each-ref --format='%(creatordate:iso-strict)' "refs/tags/$1"
}

:<<'DOC'
The repository's default branch, resolved from origin/HEAD. Falls back to "main"
when origin/HEAD is unset (e.g. a shallow clone that did not fetch it).

Usage: git_default_branch   # -> main
DOC
git_default_branch() {
  __git_default_branch__ref="$(git -C "$(__git_api__repo)" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)"
  __git_default_branch__ref="${__git_default_branch__ref#origin/}"
  printf '%s\n' "${__git_default_branch__ref:-main}"
}

:<<'DOC'
Fetch refs needed for a three-dot diff without cloning full history. Prefers
--shallow-since (override with SHELLOPS_DIFF_SINCE or the since argument);
falls back to a depth-1 fetch of base when it is still missing.

Usage: git_ensure_refs_for_diff <base-ref> <head-ref> [since]
DOC
git_ensure_refs_for_diff() {
  __git_ensure_refs_for_diff__base="$1"
  __git_ensure_refs_for_diff__head="$2"
  __git_ensure_refs_for_diff__since="${3:-${SHELLOPS_DIFF_SINCE:-90.days.ago}}"
  __git_ensure_refs_for_diff__repo="$(__git_api__repo)"
  __git_ensure_refs_for_diff__remote="${GIT_REMOTE:-origin}"

  git_ref_exists "$__git_ensure_refs_for_diff__base" && git_ref_exists "$__git_ensure_refs_for_diff__head" && return 0

  git -C "$__git_ensure_refs_for_diff__repo" fetch --quiet \
    --shallow-since="$__git_ensure_refs_for_diff__since" \
    "$__git_ensure_refs_for_diff__remote" \
    "$__git_ensure_refs_for_diff__base" "$__git_ensure_refs_for_diff__head" 2>/dev/null || true

  if ! git_ref_exists "$__git_ensure_refs_for_diff__base"; then
    git -C "$__git_ensure_refs_for_diff__repo" fetch --quiet --depth=1 \
      "$__git_ensure_refs_for_diff__remote" "$__git_ensure_refs_for_diff__base"
  fi
}

:<<'DOC'
List paths changed on the head side since base diverged (three-dot diff).

Usage: git_diff_name_only <base-ref> <head-ref>
DOC
git_diff_name_only() {
  git -C "$(__git_api__repo)" diff --name-only "${1}...${2}"
}

:<<'DOC'
List the paths git reports as added (status A) on the head side since base
diverged. A rename or copy is not an addition, so it is excluded.

Usage: git_diff_added_name_only <base-ref> <head-ref>
DOC
git_diff_added_name_only() {
  git -C "$(__git_api__repo)" diff --diff-filter=A --name-only "${1}...${2}"
}

:<<'DOC'
Print the first line of path at ref (for shebang checks on deleted files).

Usage: git_show_first_line <ref> <path>
DOC
git_show_first_line() {
  git -C "$(__git_api__repo)" show "${1}:${2}" 2>/dev/null | head -n1
}

:<<'DOC'
Print the new-file line numbers added to <path> in the staged diff (--cached),
one per line. Read from the -U0 hunk headers: `@@ -a,b +c,d @@` adds the d lines
starting at c (a single-line hunk omits ,d and adds one line at c).

Usage: git_staged_added_lines <path>
DOC
git_staged_added_lines() {
  git -C "$(__git_api__repo)" diff --cached -U0 -- "$1" \
    | awk -f "$SHELLOPS_DIR/lib/git/added_lines.awk"
}

:<<'DOC'
Print submodule paths declared in .gitmodules.

Usage: git_submodule_paths
DOC
git_submodule_paths() {
  __git_submodule_paths__repo="$(__git_api__repo)"
  __git_submodule_paths__modules="$__git_submodule_paths__repo/.gitmodules"
  [ -f "$__git_submodule_paths__modules" ] || return 0
  git -C "$__git_submodule_paths__repo" config --file "$__git_submodule_paths__modules" --get-regexp 'submodule\..*\.path' \
    | awk '{print $2}'
}

:<<'DOC'
Print the files under a directory, one per line, relative to it: the git index
when the directory is inside a work tree, otherwise a hidden-path-pruned find
(for non-repo trees, e.g. test fixtures).

args:
  $1  The directory to list (defaults to the repo root)

Usage: git_tracked_files "$dir"
DOC
git_tracked_files() {
  __git_tracked_files__dir="${1:-$(__git_api__repo)}"
  if git -C "$__git_tracked_files__dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git -C "$__git_tracked_files__dir" ls-files
  else
    ( cd "$__git_tracked_files__dir" && find . -type f ! -path '*/.*' | sed 's|^\./||' )
  fi
}
