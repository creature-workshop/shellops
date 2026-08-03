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
  <forge>_change_request_refs   <forge>_current_review
  <forge>_review_labels

<forge>_merged_reviews_since "$since" "$branch" returns a JSON array of
the code reviews merged into <branch> at or after the ISO timestamp <since>,
each shaped {iid, merged_at, labels:[title...]}. An empty <since> means
"from genesis".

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

<forge>_change_request_refs "$commit_text" returns the change-request
numbers (pull/merge request iids) referenced in the given commit-message
text, one per line, per the forge's own merge/commit reference convention.

Adaptors source this file so their direct callers (e.g. a CLI pinned to one
backend) also get the option constructors.
DOC

import "$SHELLOPS_DIR/lib/manifest/api.sh"

:<<'DOC'
Default release options populated with owner/repo from manifest.json.

The .ref key is the commit or branch the release targets.

Usage: forge_new_release_options
DOC
forge_new_release_options() {
  @set "{}" \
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
  @set "{}" \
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
  @set "{}" \
    '.owner'     "$(manifest_get org)" \
    '.repo'      "$(manifest_get repo)" \
    '.title'     "" \
    '.head'      "" \
    '.base'      "main" \
    '.body'      "" \
    '.assignees' "[]" \
    '.labels'    "[]" \
    '.token'     ""
}

:<<'DOC'
Default label options populated with owner/repo from manifest.json.

Usage: forge_new_label_options
DOC
forge_new_label_options() {
  @set "{}" \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.token' ""
}

:<<'DOC'
Default org options for project discovery.

Usage: forge_new_org_options
DOC
forge_new_org_options() {
  @set '{}' \
    '.org'   "$(manifest_get org)" \
    '.token' ""
}
