#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Local git repository helpers: shallow fetch and diff operations, and
classification of the git operations a shell command performs.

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
The checked-out branch, or nothing on a detached HEAD.

Usage: git_current_branch   # -> feat/some-slug, or ""
DOC
git_current_branch() {
  __git_current_branch__ref="$(git -C "$(__git_api__repo)" symbolic-ref --short HEAD 2>/dev/null)" || return 0
  printf '%s\n' "$__git_current_branch__ref"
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
Print the subject and body of every commit in <range>, one after another.

A range git cannot resolve prints nothing rather than failing. The baseline of a
pushed range can be missing for reasons that are not this caller's problem: a
force-push that dropped it, or a shallow clone that never fetched it.

Usage: git_commit_text "abc123..def456"
DOC
git_commit_text() {
  git -C "$(__git_api__repo)" log --format='%s%n%b' "$1" 2>/dev/null || true
}

:<<'DOC'
Print the range covering the last <depth> commits, as <sha>..HEAD, or nothing
when the history does not reach back that far.

For callers with no better baseline to work from. Emptiness has to be the answer
for a young or shallow repository, since HEAD~<depth> would otherwise name a
commit git cannot resolve and every reader of the range would have to cope.

--verify --quiet is what makes that reliable: a bare `rev-parse HEAD~10` prints
its own argument back when it cannot resolve it, so the caller gets the string
"HEAD~10" and a failure at the same time.

Usage: git_recent_range 10
DOC
git_recent_range() {
  __git_recent_range__base="$(git -C "$(__git_api__repo)" rev-parse --verify --quiet "HEAD~${1}" || true)"

  if [ -n "$__git_recent_range__base" ]; then
    printf '%s..HEAD\n' "$__git_recent_range__base"
  fi
}

:<<'DOC'
Print the first line of path at ref (for shebang checks on deleted files).

Usage: git_show_first_line <ref> <path>
DOC
git_show_first_line() {
  git -C "$(__git_api__repo)" show "${1}:${2}" 2>/dev/null | head -n1
}

:<<'DOC'
Print <path> as the index spells it: relative to the repository root.

A pathspec on the command line may be absolute, but an index or tree lookup
(`git show :<path>`) may not, so anything reading a staged blob converts first.
A path already relative is returned unchanged.

Usage: git_index_path <path>
DOC
git_index_path() {
  __git_index_path__repo="$(__git_api__repo)"
  printf '%s\n' "${1#"$__git_index_path__repo"/}"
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

:<<'DOC'
Prints the push classification of a command against a space-separated
protected-branch list: "protected" when a push names a protected branch in a
refspec or branch argument, "bare<TAB>path" when a push gives no refspec (path
is its `git -C` argument, possibly empty), "none" otherwise. Command operators
split the command into segments judged alone; a protected finding outranks a
bare one.

Usage: git_push_class "$command" "main master"
DOC
git_push_class() {
  printf '%s\n' "$1" \
    | awk \
      -v branches="$2" \
      -f "$SHELLOPS_DIR/lib/git/shell_lex.awk" \
      -f "$SHELLOPS_DIR/lib/git/push_class.awk"
}
