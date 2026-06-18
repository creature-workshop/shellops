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
    operation. The shapes are a *superset* across forges: forgejo ignores
    GitLab-only keys (.ref on a release; .tag_name/.link_type on an upload)
    and vice versa, so a single constructor serves every backend.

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

<forge>_merged_reviews_since "$since" "$branch" returns a JSON array of
the code reviews merged into <branch> at or after the ISO timestamp <since>,
each shaped {iid, merged_at, labels:[title...]}. An empty <since> means
"from genesis". GitLab implements it; Forgejo errors (not yet implemented).

<forge>_default_branch returns the repository's default branch (the release
line). GitLab reads it from CI; both forges fall back to git.

Adaptors source this file so their direct callers (e.g. a CLI pinned to one
backend) also get the option constructors.
DOC

import "$SHELLOPS_DIR/lib/manifest/api.sh"

:<<'DOC'
Default release options populated with owner/repo from manifest.json.

The .ref key is consumed only by the GitLab adaptor (release commit/branch);
other backends ignore it.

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

The .tag_name and .link_type keys are consumed only by the GitLab adaptor
(GitLab keys releases by tag and registers assets as typed links); other
backends ignore them.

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
