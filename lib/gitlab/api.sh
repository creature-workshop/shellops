#!/usr/bin/env bash

:<<'DOC'
GitLab API client for releases, merge requests, issue notes, label CRUD,
and group project discovery.

Folder-style barrel module. Sibling files:
  - *.graphql -- one GraphQL operation per file
  - *.jq      -- response shaping helpers

API protocol policy (per the plan):
  - GraphQL-first. Use for releases, merge requests, notes, project queries.
  - REST only for the two operations GitLab GraphQL does not cover:
      1. Label CRUD (no general label mutations in GraphQL).
      2. Release asset file uploads (no multipart in GraphQL -- upload
         the file via REST, then register the URL via the GraphQL
         releaseAssetLinkCreate mutation).

Mirrors the public surface of the Forgejo backend so the forge selector
can route the same caller into either backend.

Public surface (kept at parity with the Forgejo backend):
  new_release_options, new_upload_options, new_pull_request_options,
  new_label_options, new_org_options,
  create_release, upload_artifact, get_pull_request,
  gitlab_list_labels, gitlab_create_label, gitlab_edit_label,
  gitlab_list_comments, gitlab_create_comment,
  gitlab_list_org_repos, gitlab_get_raw_file,
  list_pr_comments, create_pr_comment,
  list_labels, create_label, edit_label,
  api_base, list_org_repos, get_raw_file

Notable differences from other forges:
  - Prerelease flag: GitHub and Forgejo/Gitea expose a boolean
    "prerelease" on a release; GitLab has no first-class field, so
    create_release ignores it. Callers that need to mark a release as
    preliminary should encode that in the title/body.
  - Label archival: Forgejo/Gitea can archive a label (GitHub has no
    archive concept at all). GitLab supports neither, so gitlab_edit_label
    with an archive body deletes the label instead.
  - Change-request noun: what GitHub and Forgejo/Gitea call a "pull
    request", GitLab calls a "merge request". The new_pull_request_options
    and get_pull_request names are kept for cross-forge parity, but they
    operate on MR iids.
DOC

import \
  "$SHELLOPS_DIR/lib/manifest.api.sh" \
  "$SHELLOPS_DIR/lib/http.api.sh" \
  "$SHELLOPS_DIR/lib/graphql.api.sh"

# ── Endpoint constants ───────────────────────────────────────────────

__gitlab_api__BASE="${GITLAB_API_BASE:-${CI_SERVER_URL:-https://forge.creature-workshop.com}}"
__gitlab_api__GRAPHQL_ENDPOINT="${__gitlab_api__BASE}/api/graphql"
__gitlab_api__GRAPHQL_DIR="$SHELLOPS_DIR/lib/gitlab"

__gitlab_api__LABELS_ENDPOINT="/api/v4/projects/:project_id:/labels"
__gitlab_api__LABEL_ENDPOINT="/api/v4/projects/:project_id:/labels/:label_id:"
__gitlab_api__RELEASES_ENDPOINT="/api/v4/projects/:project_id:/releases"
__gitlab_api__RELEASE_ASSETS_LINKS_ENDPOINT="/api/v4/projects/:project_id:/releases/:tag_name:/assets/links"
__gitlab_api__UPLOADS_ENDPOINT="/api/v4/projects/:project_id:/uploads"
__gitlab_api__RAW_FILE_ENDPOINT="/api/v4/projects/:project_id:/repository/files/:filepath:/raw"

# ── Options factories ────────────────────────────────────────────────

:<<'DOC'
Resolves the GitLab API base URL from GITLAB_API_BASE (same default as
internal requests use).

Usage: gitlab_api_base
DOC
function gitlab_api_base() {
  printf '%s\n' "$__gitlab_api__BASE"
}

:<<'DOC'
Creates default release options populated with owner/repo from manifest.json.

Usage: new_release_options
DOC
function new_release_options() {
  jq_set "{}" \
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
Creates default upload options populated with owner/repo from manifest.json.

Usage: new_upload_options
DOC
function new_upload_options() {
  jq_set "{}" \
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
Creates default pull request (merge request) options populated with
owner/repo from manifest.json.

The forgejo client exposes this as new_pull_request_options. We keep that
name here for selector parity, but GitLab calls them merge requests.

Usage: new_pull_request_options
DOC
function new_pull_request_options() {
  jq_set "{}" \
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
Creates default label options populated with owner/repo from manifest.json.

Usage: new_label_options
DOC
function new_label_options() {
  jq_set "{}" \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.token' ""
}

:<<'DOC'
Creates default org options for project discovery.

Usage: new_org_options
DOC
function new_org_options() {
  jq_set '{}' \
    '.org'   "$(manifest_get org)" \
    '.token' ""
}

# ── Auth & token helpers ─────────────────────────────────────────────

function __gitlab_api__validate_token() {
  local options="$1"
  local token

  token="$(jq_get "$options" '.token')"
  if ! jq_defined "$token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$token"
}

# GitLab accepts personal access tokens, deploy tokens, and OAuth tokens
# via the "Bearer" Authorization header. Project access tokens work too.
function __gitlab_api__http_opts() {
  jq_set '{}' '.auth' "Bearer $1"
}

# ── Project identifier helpers ───────────────────────────────────────

:<<'DOC'
Resolves the full project path (e.g. "group/subgroup/repo") for the
selected project. Unlike Forgejo's flat owner/repo, GitLab supports
nested subgroups, so we resolve through a fallback chain rather than a
single source:

  1. explicit .owner/.repo in options (caller override)
  2. CI_PROJECT_PATH       (always set in GitLab CI; subgroup-correct)
  3. the origin git remote (works on and off CI; subgroup-correct)
  4. manifest org/repo     (flat fallback for the simple case)

Keeping manifest.json as a minimal logical identity (org/repo) means
repos don't have to hand-encode their namespace; the concrete path is
discovered from the environment. See follow-up: generalize org/repo
across GitHub/GitLab/Gitea/Woodpecker.

Usage:
  __gitlab_api__project_path '{"owner":"a","repo":"b"}'   # -> a/b
DOC
function __gitlab_api__project_path() {
  local options="$1"
  local owner repo path

  owner="$(jq_get "$options" '.owner')"
  repo="$(jq_get "$options" '.repo')"
  if jq_defined "$owner" && jq_defined "$repo"; then
    printf '%s/%s\n' "$owner" "$repo"
    return 0
  fi

  if [[ -n "${CI_PROJECT_PATH:-}" ]]; then
    printf '%s\n' "$CI_PROJECT_PATH"
    return 0
  fi

  if path="$(__gitlab_api__project_path_from_remote)" && [[ -n "$path" ]]; then
    printf '%s\n' "$path"
    return 0
  fi

  owner="$(manifest_get org)"
  repo="$(manifest_get repo)"
  if [[ -n "$owner" && -n "$repo" ]]; then
    printf '%s/%s\n' "$owner" "$repo"
    return 0
  fi

  error "Cannot resolve project path. Set CI_PROJECT_PATH, an origin remote, or manifest org/repo: $(jq_dump "$options" 'del(.token)')"
  return 1
}

:<<'DOC'
Parses the "group/.../repo" path from the origin git remote, dropping
scheme, embedded credentials, host/port, and the trailing .git. Returns
non-zero (and empty) when there is no usable remote.

Handles:
  https://user:tok@host/group/sub/repo.git
  ssh://git@host:2222/group/sub/repo.git
  git@host:group/repo.git
DOC
function __gitlab_api__project_path_from_remote() {
  local url rest path

  url="$(git remote get-url origin 2>/dev/null)" || return 1
  [[ -z "$url" ]] && return 1

  case "$url" in
    *://*)
      rest="${url#*://}"   # [user@]host[:port]/group/.../repo.git
      rest="${rest#*@}"    # host[:port]/group/.../repo.git
      path="${rest#*/}"    # group/.../repo.git
      ;;
    *@*:*)
      path="${url#*:}"     # git@host:group/repo.git -> group/repo.git
      ;;
    *)
      return 1
      ;;
  esac

  path="${path%.git}"
  path="${path%/}"

  # No path component (e.g. URL was just a host) -> unusable.
  if [[ -z "$path" || "$path" == "$url" || "$path" != *"/"* ]]; then
    return 1
  fi

  printf '%s\n' "$path"
}

:<<'DOC'
Returns the URL-encoded project ID for REST endpoints. GitLab REST accepts
either a numeric ID or a URL-encoded full path. Every path separator is
encoded so nested subgroups resolve correctly.

Usage:
  __gitlab_api__project_id '{"owner":"a","repo":"b"}'        # -> a%2Fb
  CI_PROJECT_PATH=g/sub/r __gitlab_api__project_id '{}'      # -> g%2Fsub%2Fr
DOC
function __gitlab_api__project_id() {
  local options="$1"
  local path

  path="$(__gitlab_api__project_path "$options")" || return 1
  printf '%s\n' "${path//\//%2F}"
}

:<<'DOC'
Wraps an MR/issue iid as an explicit JSON string for GraphQL variables.

GitLab GraphQL declares iid as String!, but jq_set promotes numeric
strings to JSON numbers (via --argjson), which the server rejects with
"Variable $iid of type String! was provided invalid value". Emitting a
quoted JSON string forces jq_set to keep it a string.

Usage: jq_set '{}' '.iid' "$(__gitlab_api__iid_var "$iid")"
DOC
function __gitlab_api__iid_var() {
  jq -Rn --arg v "$1" '$v'
}

# Read a sibling .graphql file. Mirrors graphql_load but resolves to the
# folder-style barrel layout (siblings of api.sh) instead of the central
# lib/graphql/<service>/ directory used by older clients.
function __gitlab_api__load_graphql() {
  local operation="$1"
  local filepath="$__gitlab_api__GRAPHQL_DIR/$operation.graphql"

  if [[ ! -f "$filepath" ]]; then
    error "GitLab GraphQL document not found: $filepath"
    return 1
  fi

  cat "$filepath"
}

# REST URL builder. Substitutes :placeholder: tokens against the values
# read out of $options.
function __gitlab_api__rest_url() {
  local options="$1" template="$2"
  local url project_id

  project_id="$(__gitlab_api__project_id "$options")" || return 1

  url="${__gitlab_api__BASE}${template}"
  url="${url//:project_id:/$project_id}"

  local tag_name release_id label_id filepath
  tag_name="$(jq_get "$options" '.tag_name' '')"
  release_id="$(jq_get "$options" '.release_id' '')"
  label_id="$(jq_get "$options" '.label_id' '')"
  filepath="$(jq_get "$options" '.filepath_encoded' '')"

  url="${url//:tag_name:/$tag_name}"
  url="${url//:release_id:/$release_id}"
  url="${url//:label_id:/$label_id}"
  url="${url//:filepath:/$filepath}"

  echo "$url"
}

# ── Release operations ───────────────────────────────────────────────

:<<'DOC'
Creates a release on GitLab via GraphQL releaseCreate.

Usage: create_release "$release_options"

  Required: tag_name, token
  Optional: name, body (-> description), ref

Note: GitLab does not support a "prerelease" boolean. The .prerelease
option in $release_options is silently ignored. Callers that need to
mark a release as preliminary should encode that in title/body.
DOC
function create_release() {
  local options="$1"
  local token query variables http_opts project_path tag_name name body ref result

  token="$(__gitlab_api__validate_token "$options")" || return 1
  project_path="$(__gitlab_api__project_path "$options")" || return 1

  tag_name="$(jq_get "$options" '.tag_name')"
  if ! jq_defined "$tag_name"; then
    error "Cannot create release. Missing tag_name."
    return 1
  fi

  name="$(jq_get "$options" '.name' '')"
  body="$(jq_get "$options" '.body' '')"
  ref="$(jq_get "$options" '.ref' '')"

  query="$(__gitlab_api__load_graphql 'create-release')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath' "$project_path" \
    '.tagName'     "$tag_name" \
    '.name'        "$name" \
    '.description' "$body" \
    '.ref'         "$ref"
  )"
  http_opts="$(__gitlab_api__http_opts "$token")"

  result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$query" \
      "$variables"
  )" || return 1

  __gitlab_api__check_mutation_errors "$result" 'releaseCreate' || return 1

  # Emit a shape that looks Forgejo-ish so callers (like publish-release)
  # can keep reading `.id`. GitLab releases are keyed by tag_name, so we
  # surface that as both the id and tag_name fields.
  local release
  release="$(jq_get "$result" '.releaseCreate.release')"
  jq_set "$release" '.id' "$tag_name"
}

:<<'DOC'
Uploads a file as a release asset on GitLab. Two-step process: upload the
binary via the REST /uploads endpoint (which returns a URL), then attach
that URL to the release via the releaseAssetLinkCreate GraphQL mutation.

Usage: upload_artifact "$upload_options"

  Required: tag_name (NOT release_id), filename, filepath, token
  Optional: link_type (default "other"; also "runbook", "package", "image")
DOC
function upload_artifact() {
  local options="$1"
  local token filepath filename tag_name link_type
  local upload_url upload_response asset_url
  local project_path query variables http_opts result

  token="$(__gitlab_api__validate_token "$options")" || return 1
  filepath="$(jq_get "$options" '.filepath')"
  filename="$(jq_get "$options" '.filename')"
  tag_name="$(jq_get "$options" '.tag_name')"
  link_type="$(jq_get "$options" '.link_type' 'other')"

  if [[ -z "$filepath" || -z "$filename" ]]; then
    error "Incomplete file upload information. name: '$filename', path: '$filepath'"
    return 1
  fi
  if ! jq_defined "$tag_name"; then
    error "Cannot upload asset. Missing tag_name (GitLab release links are keyed by tag)."
    return 1
  fi

  upload_url="$(__gitlab_api__rest_url "$options" "$__gitlab_api__UPLOADS_ENDPOINT")" || return 1
  http_opts="$(__gitlab_api__http_opts "$token")"

  log "Uploading $filename to GitLab project uploads..."
  upload_response="$(http_upload "$upload_url" "$filepath" "$http_opts")" || return 1

  # /uploads returns {markdown, url, alt, full_path}. We want the full URL
  # so the release asset link can be resolved from anywhere.
  local relative_url
  relative_url="$(jq_get "$upload_response" '.url')"
  if [[ -z "$relative_url" || "$relative_url" == "null" ]]; then
    error "GitLab upload response did not include a .url field: $(jq_dump "$upload_response")"
    return 1
  fi

  # /uploads.url is relative to the project. Prepend the base + project path
  # so the resulting asset URL is dereferenceable from any client.
  project_path="$(__gitlab_api__project_path "$options")" || return 1
  asset_url="${__gitlab_api__BASE}/${project_path}${relative_url}"

  query="$(__gitlab_api__load_graphql 'create-release-asset-link')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath' "$project_path" \
    '.tagName'     "$tag_name" \
    '.name'        "$filename" \
    '.url'         "$asset_url" \
    '.linkType'    "$link_type"
  )"

  result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$query" \
      "$variables"
  )" || return 1

  __gitlab_api__check_mutation_errors "$result" 'releaseAssetLinkCreate' || return 1

  jq_get "$result" '.releaseAssetLinkCreate.link'
}

# ── Merge request (pull request) operations ──────────────────────────

:<<'DOC'
Fetches merge request metadata from GitLab. Returns a shape that matches
the Forgejo pull request response so forge-agnostic callers can stay
unchanged.

Usage: get_pull_request '{"pr_number":1, "token":"xxx"}'

  pr_number is the MR iid. owner/repo fall back to manifest.json.
DOC
function get_pull_request() {
  local options="$1"
  local token query variables http_opts project_path iid result mr

  token="$(__gitlab_api__validate_token "$options")" || return 1
  project_path="$(__gitlab_api__project_path "$options")" || return 1

  iid="$(jq_get "$options" '.pr_number')"
  if ! jq_defined "$iid"; then
    error "Cannot fetch pull request. Missing pr_number (MR iid)."
    return 1
  fi

  query="$(__gitlab_api__load_graphql 'get-merge-request')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath' "$project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$iid")"
  )"
  http_opts="$(__gitlab_api__http_opts "$token")"

  result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$query" \
      "$variables"
  )" || return 1

  mr="$(jq_get "$result" '.project.mergeRequest')"
  if ! jq_defined "$mr"; then
    error "GitLab merge request !${iid} not found in ${project_path}"
    return 1
  fi

  jq_run "$__gitlab_api__GRAPHQL_DIR/flatten_merge_request.jq" "$mr"
}

:<<'DOC'
Creates a merge request via GitLab GraphQL.

Usage: gitlab_create_pull_request "$pull_request_options"

  pull_request_options must include .title, .head (sourceBranch),
  .base (targetBranch), and .token.
DOC
function gitlab_create_pull_request() {
  local options="$1"
  local token query variables http_opts project_path result
  local title head base body labels assignees

  token="$(__gitlab_api__validate_token "$options")" || return 1
  project_path="$(__gitlab_api__project_path "$options")" || return 1

  title="$(jq_get "$options" '.title')"
  head="$(jq_get "$options" '.head')"
  base="$(jq_get "$options" '.base' 'main')"
  body="$(jq_get "$options" '.body' '')"
  labels="$(jq_get "$options" '.labels' '[]')"
  assignees="$(jq_get "$options" '.assignees' '[]')"

  if ! jq_defined "$title" || ! jq_defined "$head"; then
    error "Cannot create merge request. Missing title or head (source branch)."
    return 1
  fi

  query="$(__gitlab_api__load_graphql 'create-merge-request')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath'  "$project_path" \
    '.title'        "$title" \
    '.sourceBranch' "$head" \
    '.targetBranch' "$base" \
    '.description'  "$body" \
    '.labels'       "$labels" \
    '.assigneeIds'  "$assignees"
  )"
  http_opts="$(__gitlab_api__http_opts "$token")"

  result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$query" \
      "$variables"
  )" || return 1

  __gitlab_api__check_mutation_errors "$result" 'mergeRequestCreate' || return 1

  jq_get "$result" '.mergeRequestCreate.mergeRequest'
}

# ── Issue/MR notes (comments) ────────────────────────────────────────

:<<'DOC'
Lists all notes (comments) on a GitLab issue, handling pagination.

Usage: gitlab_list_comments "$comment_options"

  comment_options must include .issue_number and .token.
DOC
function gitlab_list_comments() {
  local options="$1"
  local token query variables http_opts project_path iid

  token="$(__gitlab_api__validate_token "$options")" || return 1
  project_path="$(__gitlab_api__project_path "$options")" || return 1

  iid="$(jq_get "$options" '.issue_number')"
  if ! jq_defined "$iid"; then
    error "Cannot list comments. Missing issue_number (iid)."
    return 1
  fi

  query="$(__gitlab_api__load_graphql 'list-issue-notes')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath' "$project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$iid")"
  )"
  http_opts="$(__gitlab_api__http_opts "$token")"

  graphql_paginate \
    "$__gitlab_api__GRAPHQL_ENDPOINT" \
    "$http_opts" \
    "$query" \
    "$variables" \
    '.project.issue.notes'
}

:<<'DOC'
Creates a note (comment) on a GitLab issue.

The createNote mutation requires the global Noteable GID (e.g.
"gid://gitlab/Issue/123"), not the project-scoped iid. We resolve it
with one extra round-trip.

Usage: gitlab_create_comment "$comment_options" "$body"

  comment_options must include .issue_number and .token.
DOC
function gitlab_create_comment() {
  local options="$1" body="$2"
  local token http_opts project_path iid id_query variables result issue_gid
  local create_query create_variables create_result

  token="$(__gitlab_api__validate_token "$options")" || return 1
  project_path="$(__gitlab_api__project_path "$options")" || return 1

  iid="$(jq_get "$options" '.issue_number')"
  if ! jq_defined "$iid"; then
    error "Cannot create comment. Missing issue_number (iid)."
    return 1
  fi

  http_opts="$(__gitlab_api__http_opts "$token")"

  id_query="$(__gitlab_api__load_graphql 'get-issue-id')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath' "$project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$iid")"
  )"

  result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$id_query" \
      "$variables"
  )" || return 1

  issue_gid="$(jq_get "$result" '.project.issue.id')"
  if [[ -z "$issue_gid" || "$issue_gid" == "null" ]]; then
    error "Could not resolve GitLab issue GID for !${iid} in ${project_path}"
    return 1
  fi

  create_query="$(__gitlab_api__load_graphql 'create-note')" || return 1
  create_variables="$(jq_set '{}' \
    '.noteableId' "$issue_gid" \
    '.body'       "$body"
  )"

  create_result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$create_query" \
      "$create_variables"
  )" || return 1

  __gitlab_api__check_mutation_errors "$create_result" 'createNote' || return 1

  jq_get "$create_result" '.createNote.note'
}

:<<'DOC'
Creates a note on a GitLab merge request. Same workflow as the issue
variant but resolves the MR GID instead.

Usage: gitlab_create_mr_comment "$options" "$body"

  options must include .pr_number (MR iid) and .token.
DOC
function gitlab_create_mr_comment() {
  local options="$1" body="$2"
  local token http_opts project_path iid id_query variables result mr_gid
  local create_query create_variables create_result

  token="$(__gitlab_api__validate_token "$options")" || return 1
  project_path="$(__gitlab_api__project_path "$options")" || return 1

  iid="$(jq_get "$options" '.pr_number')"
  if ! jq_defined "$iid"; then
    error "Cannot create MR comment. Missing pr_number (MR iid)."
    return 1
  fi

  http_opts="$(__gitlab_api__http_opts "$token")"

  id_query="$(__gitlab_api__load_graphql 'get-mr-id')" || return 1
  variables="$(jq_set '{}' \
    '.projectPath' "$project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$iid")"
  )"

  result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$id_query" \
      "$variables"
  )" || return 1

  mr_gid="$(jq_get "$result" '.project.mergeRequest.id')"
  if [[ -z "$mr_gid" || "$mr_gid" == "null" ]]; then
    error "Could not resolve GitLab MR GID for !${iid} in ${project_path}"
    return 1
  fi

  create_query="$(__gitlab_api__load_graphql 'create-note')" || return 1
  create_variables="$(jq_set '{}' \
    '.noteableId' "$mr_gid" \
    '.body'       "$body"
  )"

  create_result="$(
    graphql_request \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$create_query" \
      "$create_variables"
  )" || return 1

  __gitlab_api__check_mutation_errors "$create_result" 'createNote' || return 1

  jq_get "$create_result" '.createNote.note'
}

# ── Label operations (REST: GraphQL has no general label CRUD) ───────

:<<'DOC'
Lists all repository labels, handling pagination automatically.

Returns labels normalized to the Forgejo response shape (color without
leading '#') so labels.api.sh diff_labels works unchanged.

Usage: gitlab_list_labels "$label_options"
DOC
function gitlab_list_labels() {
  local options="$1"
  local token endpoint http_opts page limit all_labels

  token="$(__gitlab_api__validate_token "$options")" || return 1
  endpoint="$(__gitlab_api__rest_url "$options" "$__gitlab_api__LABELS_ENDPOINT")" || return 1
  http_opts="$(__gitlab_api__http_opts "$token")"

  page=1
  limit=100
  all_labels="[]"

  while true; do
    local result count
    result="$(http_get "${endpoint}?page=${page}&per_page=${limit}" "$http_opts")" || return 1
    count="$(jq_len "$result")"
    all_labels="$(jq_concat "$all_labels" "$result")"

    if (( count < limit )); then
      break
    fi
    (( page++ ))
  done

  # Reshape to forgejo-compatible records so diff_labels matches without
  # any forge-specific normalization.
  jq_run "$__gitlab_api__GRAPHQL_DIR/flatten_labels.jq" "$all_labels"
}

:<<'DOC'
Creates a label on the repository.

Usage: gitlab_create_label "$label_options" "$label_data"

  label_data is a JSON object with: name, color, description
  GitLab requires color to be hash-prefixed (#rrggbb); it is added
  automatically if missing.
DOC
function gitlab_create_label() {
  local options="$1" label_data="$2"
  local token endpoint http_opts body

  token="$(__gitlab_api__validate_token "$options")" || return 1
  endpoint="$(__gitlab_api__rest_url "$options" "$__gitlab_api__LABELS_ENDPOINT")" || return 1
  http_opts="$(__gitlab_api__http_opts "$token")"

  body="$(__gitlab_api__normalize_label_body "$label_data")"
  http_post "$endpoint" "$body" "$http_opts"
}

:<<'DOC'
Updates a label on the repository.

GitLab uses PUT (not PATCH) for label updates. When edit_data carries
{"is_archived": true} -- the Forgejo archive sentinel -- GitLab has no
archive; we delete the label instead so the diff outcome matches.

Usage: gitlab_edit_label "$label_options" "$edit_data"

  label_options must include .label_id (numeric label id from GitLab).
  edit_data is a JSON object with any of: name, color, description.
DOC
function gitlab_edit_label() {
  local options="$1" edit_data="$2"
  local token endpoint http_opts body is_archived

  token="$(__gitlab_api__validate_token "$options")" || return 1
  endpoint="$(__gitlab_api__rest_url "$options" "$__gitlab_api__LABEL_ENDPOINT")" || return 1
  http_opts="$(__gitlab_api__http_opts "$token")"

  is_archived="$(jq_get "$edit_data" '.is_archived' 'false')"
  if [[ "$is_archived" == "true" ]]; then
    http_delete "$endpoint" "$http_opts"
    return $?
  fi

  body="$(__gitlab_api__normalize_label_body "$edit_data")"
  # GitLab labels API uses PUT, not PATCH. http.api.sh doesn't expose
  # an http_put wrapper yet, so we drop down to http_request directly.
  http_request "PUT" "$endpoint" "$body" "$(jq_set "$http_opts" '.content_type' 'application/json')"
}

function __gitlab_api__normalize_label_body() {
  local data="$1"
  local color name description payload

  name="$(jq_get "$data" '.name' '')"
  color="$(jq_get "$data" '.color' '')"
  description="$(jq_get "$data" '.description' '')"

  if [[ -n "$color" && "$color" != "#"* ]]; then
    color="#${color}"
  fi

  payload="$(jq_set '{}' \
    '.name'        "$name" \
    '.color'       "$color" \
    '.description' "$description"
  )"

  # Strip empties so PATCH-like partial updates don't clobber unset fields.
  jq_dump "$payload" 'with_entries(select(.value != "" and .value != null))'
}

# ── Group (org) project discovery ────────────────────────────────────

:<<'DOC'
Lists all non-archived projects in a GitLab group, handling pagination.

Returns projects shaped like the Forgejo response (name, full_name,
archived, html_url, etc.) so callers can stay forge-agnostic.

Usage: gitlab_list_org_repos "$org_options"
DOC
function gitlab_list_org_repos() {
  local options="$1"
  local token query variables http_opts org all_nodes

  token="$(__gitlab_api__validate_token "$options")" || return 1
  org="$(jq_get "$options" '.org')"
  if ! jq_defined "$org"; then
    error "Cannot list group projects. Missing org."
    return 1
  fi

  query="$(__gitlab_api__load_graphql 'list-group-projects')" || return 1
  variables="$(jq_set '{}' '.groupPath' "$org")"
  http_opts="$(__gitlab_api__http_opts "$token")"

  all_nodes="$(
    graphql_paginate \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$http_opts" \
      "$query" \
      "$variables" \
      '.group.projects'
  )" || return 1

  jq_run "$__gitlab_api__GRAPHQL_DIR/flatten_group_projects.jq" "$all_nodes"
}

# ── Raw file fetch ───────────────────────────────────────────────────

:<<'DOC'
Fetches a raw file from a GitLab repository.

Implementation note: GraphQL Repository.blobs technically covers this
(rawTextBlob field), but it b64-encodes binary content in a separate
field and the REST raw endpoint streams the file as-is regardless of
content type. REST keeps the function shape one-call and forge-parallel
with forgejo_get_raw_file.

Usage: gitlab_get_raw_file "$options" "$filepath" [ref]

  options must include .owner and .repo and .token.
  ref defaults to "HEAD" if not provided.
DOC
function gitlab_get_raw_file() {
  local options="$1" filepath="$2" ref="${3:-HEAD}"
  local token endpoint http_opts encoded_path opts_with_path

  token="$(__gitlab_api__validate_token "$options")" || return 1

  # GitLab's file path segment must be URL-encoded (slashes become %2F).
  encoded_path="$(__gitlab_api__url_encode "$filepath")"
  opts_with_path="$(jq_set "$options" '.filepath_encoded' "$encoded_path")"

  endpoint="$(__gitlab_api__rest_url "$opts_with_path" "$__gitlab_api__RAW_FILE_ENDPOINT")" || return 1
  endpoint="${endpoint}?ref=${ref}"
  http_opts="$(__gitlab_api__http_opts "$token")"

  http_get "$endpoint" "$http_opts"
}

# Minimal URL-encoder for path segments. Encodes characters that are
# unsafe in URL segments according to RFC 3986; in particular `/`.
function __gitlab_api__url_encode() {
  local input="$1"
  local i char encoded=""

  for (( i = 0; i < ${#input}; i++ )); do
    char="${input:$i:1}"
    case "$char" in
      [a-zA-Z0-9.~_-]) encoded+="$char" ;;
      *) encoded+="$(printf '%%%02X' "'$char")" ;;
    esac
  done

  printf '%s' "$encoded"
}

# ── GraphQL mutation error helper ────────────────────────────────────

# GitLab GraphQL returns user errors as a `.errors` array on the mutation
# payload (separate from the top-level GraphQL .errors that graphql_request
# already handles). Surface them with the operation name for debugging.
function __gitlab_api__check_mutation_errors() {
  local result="$1" mutation="$2"
  local errors count

  errors="$(jq_get "$result" ".${mutation}.errors" '[]')"
  count="$(jq_len "$errors")"

  if (( count > 0 )); then
    error "GitLab ${mutation} mutation failed: $(jq_join "$errors" "; ")"
    return 1
  fi
}

# ── Bare-name parity aliases (see lib/forge.api.sh) ──────────────────

function __gitlab_api__normalize_pr_options() {
  local options="$1"
  local pr_num issue_num chosen owner repo

  pr_num="$(jq_get "$options" '.pr_number' '')"
  issue_num="$(jq_get "$options" '.issue_number' '')"

  chosen="$pr_num"
  [[ -z "$chosen" ]] && chosen="$issue_num"

  # Pass through any caller-supplied owner/repo, but do NOT backfill from
  # the manifest here. The manifest identity is flat (org/repo) and would
  # shadow CI_PROJECT_PATH / the git remote in __gitlab_api__project_path,
  # collapsing a nested path like group/sub/repo to group/repo. Leaving
  # owner/repo empty lets the resolver use its subgroup-correct fallback
  # chain (CI_PROJECT_PATH -> remote -> manifest).
  owner="$(jq_get "$options" '.owner' '')"
  repo="$(jq_get "$options" '.repo' '')"

  jq_set "$options" \
    '.pr_number'    "$chosen" \
    '.issue_number' "$chosen" \
    '.owner'        "$owner" \
    '.repo'         "$repo"
}

function list_pr_comments() {
  local options="$1"
  local token base iid endpoint http_opts project_id
  local page=1 limit=100 all="[]"

  options="$(__gitlab_api__normalize_pr_options "$options")"

  # Subgroup-aware project id (CI_PROJECT_PATH -> remote -> manifest).
  project_id="$(__gitlab_api__project_id "$options")" || return 1

  token="$(jq_get "$options" '.token')"
  if ! jq_defined "$token"; then
    error "list_pr_comments: no authorization token set"
    return 1
  fi

  iid="$(jq_get "$options" '.pr_number')"
  if ! jq_defined "$iid"; then
    error "list_pr_comments: missing pr_number (MR iid)"
    return 1
  fi

  base="$(gitlab_api_base)"
  endpoint="${base}/api/v4/projects/${project_id}/merge_requests/${iid}/notes"
  http_opts="$(jq_set '{}' '.auth' "Bearer $token")"

  while true; do
    local result count
    result="$(http_get "${endpoint}?page=${page}&per_page=${limit}" "$http_opts")" || return 1
    count="$(jq_len "$result")"
    all="$(jq_concat "$all" "$result")"

    if (( count < limit )); then
      break
    fi
    (( page++ ))
  done

  echo "$all"
}

function create_pr_comment() {
  local options="$1" body="$2"
  options="$(__gitlab_api__normalize_pr_options "$options")"
  gitlab_create_mr_comment "$options" "$body"
}

function list_labels() { gitlab_list_labels "$@"; }
function create_label() { gitlab_create_label "$@"; }
function edit_label() { gitlab_edit_label "$@"; }
function api_base() { gitlab_api_base; }
function list_org_repos() { gitlab_list_org_repos "$@"; }
function get_raw_file() { gitlab_get_raw_file "$@"; }
