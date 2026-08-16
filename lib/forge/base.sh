#!/bin/sh

:<<'DOC'
Common base for the forge adaptors (the bottom of the forge "sandwich"):

  lib/forge/api.sh        facade  -- forge_* dispatchers + selector (top)
  lib/{forgejo,gitlab}/   adaptor -- <forge>_* implementations (middle)
  lib/forge/base.sh       base    -- shared contract + option shapes (here)

This layer knows nothing about which forge is selected. It holds the pieces
that are identical across adaptors so they are written once:

  - The option constructors (forge_new_*_options). These return a JSON blob
    of defaults that callers populate with @set before invoking an
    operation. The shape is a *superset* across forges: a backend ignores
    the keys it has no use for, so a single constructor serves every backend.

Adaptor contract -- every lib/<forge>/api.sh must implement these namespaced
functions, which the facade dispatches to as forge_<op>:

  <forge>_api_base
  <forge>_create_release        <forge>_upload_artifact
  <forge>_get_pull_request      <forge>_create_pull_request
  <forge>_list_comments         <forge>_create_comment
  <forge>_list_pr_comments      <forge>_create_pr_comment
  <forge>_list_labels           <forge>_create_label        <forge>_edit_label
  <forge>_list_org_repos        <forge>_get_raw_file
  <forge>_merged_reviews_since  <forge>_default_branch
  <forge>_code_review_refs      <forge>_current_review
  <forge>_review_labels         <forge>_pushed_range

<forge>_merged_reviews_since "$since" "$branch" returns a JSON array of
the code reviews merged into <branch> at or after the ISO timestamp <since>,
each shaped {iid, merged_at, labels:[title...]}. An empty <since> means
"from genesis".

<forge>_list_pr_comments returns a code review's comments oldest first. The
forges disagree on their default order, so each adaptor asks for this one:
"which comment came first" is a question about the review, and it should not
have a different answer per backend.

<forge>_current_review returns the iid of the code review the CI run is
building, and nothing at all when it is building a branch instead. Exit status is
reserved for failure, so callers read it through a bare assignment -- that form
carries the substitution's status, and so still aborts under set -e if the lookup
genuinely breaks:

  review="$(forge_current_review)"
  [ -n "$review" ] || ...    # no review, not an error

<forge>_review_labels returns the labels of that code review as a struct array
of label names -- empty when the review carries none, which is a real answer and
not an absence. Call it only where <forge>_current_review named one.

<forge>_default_branch returns the repository's default branch (the release
line).

<forge>_code_review_refs "$commit_text" returns the code review numbers
(pull/merge request iids) referenced in the given commit-message text, one per
line, per the forge's own merge/commit reference convention.

<forge>_pushed_range returns the commit range the run was triggered for, as
<before>..<after>, and nothing at all when the runner reports no baseline -- a
first push, where the pushed-from commit does not exist. Like
<forge>_current_review, empty is a real answer read through a bare assignment.
What to read instead of a range that was never pushed is the caller's policy: a
forge knows what its runner told it and nothing more.

Adaptors source this file so their direct callers (e.g. a CLI pinned to one
backend) also get the option constructors.
DOC

import "$SHELLOPS_DIR/lib/manifest/api.sh"

# Both forges spell "there was no previous commit" as an all-zero SHA in the
# variable they push it through, so the adaptors read it from here.
__forge_base__NULL_SHA="0000000000000000000000000000000000000000"

:<<'DOC'
Assembles the range an adaptor read out of its own variables, for adaptors
implementing <forge>_pushed_range. Prints nothing when <before> is absent or the
all-zero SHA, which is the contract's "no baseline".

Usage: __forge_base__range "$before" "$after"
DOC
__forge_base__range() {
  if [ -z "$1" ] || [ "$1" = "$__forge_base__NULL_SHA" ]; then
    return 0
  fi

  printf '%s..%s\n' "$1" "$2"
}

:<<'DOC'
Default release options populated with owner/repo from manifest.json.

The .ref key is the commit or branch the release targets.

Usage: forge_new_release_options
DOC
forge_new_release_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false \
    '.ref'        "" \
    '.token'      ""
}

:<<'DOC'
Default release-asset upload options populated with owner/repo from
manifest.json.

The .tag_name key identifies the release by tag; .link_type is the uploaded
asset's link type.

Usage: forge_new_upload_options
DOC
forge_new_upload_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.release_id' "" \
    '.tag_name'   "" \
    '.filename'   "" \
    '.filepath'   "" \
    '.link_type'  "other" \
    '.token'      ""
}

:<<'DOC'
Default pull-request (GitLab: merge-request) options populated with
owner/repo from manifest.json.

Usage: forge_new_pull_request_options
DOC
forge_new_pull_request_options() {
  @obj \
    '.owner'     "$(manifest_get org)" \
    '.repo'      "$(manifest_get repo)" \
    '.title'     "" \
    '.head'      "" \
    '.base'      "main" \
    '.body'      "" \
    '.assignees' "$(@arr)" \
    '.labels'    "$(@arr)" \
    '.token'     ""
}

:<<'DOC'
Default label options populated with owner/repo from manifest.json.

Usage: forge_new_label_options
DOC
forge_new_label_options() {
  @obj \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.token' ""
}

:<<'DOC'
Default org options for project discovery.

Usage: forge_new_org_options
DOC
forge_new_org_options() {
  @obj \
    '.org'   "$(manifest_get org)" \
    '.token' ""
}
