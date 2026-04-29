#!/usr/bin/env bash

:<<'DOC'
Git helpers scoped to the repository root in PROJ.

These wrap porcelain commands shared by tooling (labels, CI, parked TIA probes).
Prefer these over ad hoc `git` invocations so behavior and quoting stay consistent.
DOC

:<<'DOC'
Lists repo-relative paths changed between two refs using three-dot symmetric
diff-from-merge-base semantics (ideal for comparing a branch to its divergence
point from base, as in pull requests).

Output is newline-separated paths suitable for jq_split.

Usage: git_diff_name_only_merge_base "$base_ref" ["$head_ref"]

Requires: PROJ.
DOC
function git_diff_name_only_merge_base() {
  local base_ref="$1"
  local head_ref="${2:-HEAD}"

  git -C "$PROJ" diff --name-only "${base_ref}...${head_ref}"
}
