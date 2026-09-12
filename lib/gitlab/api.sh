#!/bin/sh

:<<'DOC'
GitLab API client for releases, merge requests, issue notes, label CRUD,
and group project discovery.

API protocol policy:
  - GraphQL-first. Use for releases, merge requests, notes, project queries.
  - REST only for the two operations GitLab GraphQL does not cover:
      1. Label CRUD (no general label mutations in GraphQL).
      2. Release asset file uploads (no multipart in GraphQL -- upload
         the file via REST, then register the URL via the GraphQL
         releaseAssetLinkCreate mutation).

Adaptor in the forge "sandwich" (see lib/forge/base.sh): implements the
gitlab_* contract that the lib/forge/api.sh facade dispatches to, and
sources the common base for the shared option constructors.

gitlab_* contract implemented here:
  gitlab_api_base,
  gitlab_create_release, gitlab_upload_artifact,
  gitlab_get_review, gitlab_create_review,
  gitlab_list_comments, gitlab_create_comment,
  gitlab_list_review_comments, gitlab_create_review_comment,
  gitlab_list_labels, gitlab_create_label, gitlab_edit_label,
  gitlab_list_org_repos, gitlab_get_raw_file

Notable differences from other forges:
  - Prerelease flag: GitHub and Forgejo/Gitea expose a boolean
    "prerelease" on a release; GitLab has no first-class field, so
    gitlab_create_release ignores it. Callers that need to mark a release as
    preliminary should encode that in the title/body.
  - Label archival: Forgejo/Gitea can archive a label (GitHub has no
    archive concept at all). GitLab supports neither, so gitlab_edit_label
    with an archive body deletes the label instead.
  - Change-request noun: what GitHub and Forgejo/Gitea call a "pull
    request", GitLab calls a "merge request". The
    forge_new_review_options and gitlab_get_review names are
    kept for cross-forge parity, but they operate on MR iids.
DOC

import \
  "$SHELLOPS_DIR/lib/forge/base.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/graphql/api.sh" \
  "$SHELLOPS_DIR/lib/string/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/gitlab/review_merge_command.sh"

__gitlab_api__BASE="${GITLAB_API_BASE:-${CI_SERVER_URL:-https://forge.creature-workshop.com}}"
__gitlab_api__GRAPHQL_ENDPOINT="${__gitlab_api__BASE}/api/graphql"
__gitlab_api__GRAPHQL_DIR="$SHELLOPS_DIR/lib/gitlab"

__gitlab_api__LABELS_ENDPOINT="/api/v4/projects/:project_id:/labels"
__gitlab_api__LABEL_ENDPOINT="/api/v4/projects/:project_id:/labels/:label_id:"
__gitlab_api__RELEASES_ENDPOINT="/api/v4/projects/:project_id:/releases"
__gitlab_api__RELEASE_ASSETS_LINKS_ENDPOINT="/api/v4/projects/:project_id:/releases/:tag_name:/assets/links"
__gitlab_api__UPLOADS_ENDPOINT="/api/v4/projects/:project_id:/uploads"
__gitlab_api__RAW_FILE_ENDPOINT="/api/v4/projects/:project_id:/repository/files/:filepath:/raw"
__gitlab_api__COMMIT_ENDPOINT="/api/v4/projects/:project_id:/repository/commits/:sha:"

:<<'DOC'
Resolves the GitLab API base URL from GITLAB_API_BASE (same default as
internal requests use).

Usage: gitlab_api_base
DOC
gitlab_api_base() {
  printf '%s\n' "$__gitlab_api__BASE"
}

__gitlab_api__validate_token() {
  __gitlab_api__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__gitlab_api__validate_token__token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$__gitlab_api__validate_token__token"
}

:<<'DOC'
GitLab accepts personal access tokens, deploy tokens, and OAuth tokens
via the "Bearer" Authorization header. Project access tokens work too.
DOC
__gitlab_api__http_opts() {
  @obj '.auth' "Bearer $1"
}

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
__gitlab_api__project_path() {
  __gitlab_api__project_path__owner="$(@get "$1" '.owner')"
  __gitlab_api__project_path__repo="$(@get "$1" '.repo')"

  # Explicit owner/repo wins -- but only as a genuine override, not when it
  # merely echoes the flat manifest identity. The forge_new_*_options
  # constructors backfill manifest org/repo into every options blob, and the
  # manifest is namespace-flat: trusting it here collapses a nested subgroup
  # path (group/sub/repo -> group/repo). When the supplied values are just the
  # manifest identity we fall through to the subgroup-correct sources below.
  if @defined "$__gitlab_api__project_path__owner" && @defined "$__gitlab_api__project_path__repo" \
    && @is_false "$(__gitlab_api__is_manifest_identity "$__gitlab_api__project_path__owner" "$__gitlab_api__project_path__repo")"; then
    printf '%s/%s\n' "$__gitlab_api__project_path__owner" "$__gitlab_api__project_path__repo"
    return 0
  fi

  if [ -n "${CI_PROJECT_PATH:-}" ]; then
    printf '%s\n' "$CI_PROJECT_PATH"
    return 0
  fi

  if __gitlab_api__project_path__path="$(__gitlab_api__project_path_from_remote)" && [ -n "$__gitlab_api__project_path__path" ]; then
    printf '%s\n' "$__gitlab_api__project_path__path"
    return 0
  fi

  __gitlab_api__project_path__owner="$(manifest_get org)"
  __gitlab_api__project_path__repo="$(manifest_get repo)"
  if [ -n "$__gitlab_api__project_path__owner" ] && [ -n "$__gitlab_api__project_path__repo" ]; then
    printf '%s/%s\n' "$__gitlab_api__project_path__owner" "$__gitlab_api__project_path__repo"
    return 0
  fi

  error "Cannot resolve project path. Set CI_PROJECT_PATH, an origin remote, or manifest org/repo: $(@dump "$1" 'del(.token)')"
  return 1
}

:<<'DOC'
Prints the struct boolean for whether owner/repo equal the flat manifest
identity (manifest org/repo).

These are the values forge_new_*_options backfill, so this is how
__gitlab_api__project_path tells a real caller override from a manifest
backfill. Answers false when the manifest can't be read, so explicit owner/repo
still wins off-CI / in unit tests without a manifest.

Usage: if @is_true "$(__gitlab_api__is_manifest_identity "$owner" "$repo")"; then ... fi
DOC
__gitlab_api__is_manifest_identity() {
  __gitlab_api__is_manifest_identity__m_org="$(manifest_get org 2>/dev/null)" || { @false; return; }
  __gitlab_api__is_manifest_identity__m_repo="$(manifest_get repo 2>/dev/null)" || { @false; return; }

  if [ "$1" = "$__gitlab_api__is_manifest_identity__m_org" ] && [ "$2" = "$__gitlab_api__is_manifest_identity__m_repo" ]; then
    @true
  else
    @false
  fi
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
__gitlab_api__project_path_from_remote() {
  __gitlab_api__project_path_from_remote__url="$(git remote get-url origin 2>/dev/null)" || return 1
  [ -z "$__gitlab_api__project_path_from_remote__url" ] && return 1

  case "$__gitlab_api__project_path_from_remote__url" in
    *://*)
      # [user@]host[:port]/group/.../repo.git
      __gitlab_api__project_path_from_remote__rest="${__gitlab_api__project_path_from_remote__url#*://}"
      # host[:port]/group/.../repo.git
      __gitlab_api__project_path_from_remote__rest="${__gitlab_api__project_path_from_remote__rest#*@}"
      # group/.../repo.git
      __gitlab_api__project_path_from_remote__path="${__gitlab_api__project_path_from_remote__rest#*/}"
      ;;
    *@*:*)
      # git@host:group/repo.git -> group/repo.git
      __gitlab_api__project_path_from_remote__path="${__gitlab_api__project_path_from_remote__url#*:}"
      ;;
    *)
      return 1
      ;;
  esac

  __gitlab_api__project_path_from_remote__path="${__gitlab_api__project_path_from_remote__path%.git}"
  __gitlab_api__project_path_from_remote__path="${__gitlab_api__project_path_from_remote__path%/}"

  # No path component (e.g. URL was just a host) -> unusable.
  if [ -z "$__gitlab_api__project_path_from_remote__path" ] || [ "$__gitlab_api__project_path_from_remote__path" = "$__gitlab_api__project_path_from_remote__url" ]; then
    return 1
  fi
  case "$__gitlab_api__project_path_from_remote__path" in
    */*) ;;
    *) return 1 ;;
  esac

  printf '%s\n' "$__gitlab_api__project_path_from_remote__path"
}

:<<'DOC'
Returns the URL-encoded project ID for REST endpoints. GitLab REST accepts
either a numeric ID or a URL-encoded full path. Every path separator is
encoded so nested subgroups resolve correctly.

Usage:
  __gitlab_api__project_id '{"owner":"a","repo":"b"}'        # -> a%2Fb
  CI_PROJECT_PATH=g/sub/r __gitlab_api__project_id '{}'      # -> g%2Fsub%2Fr
DOC
__gitlab_api__project_id() {
  __gitlab_api__project_id__path="$(__gitlab_api__project_path "$1")" || return 1
  string_replace "$__gitlab_api__project_id__path" "/" "%2F"
}

:<<'DOC'
Wraps an MR/issue iid as an explicit JSON string for GraphQL variables.

GitLab GraphQL declares iid as String!, but @set promotes numeric
strings to JSON numbers (via --argjson), which the server rejects with
"Variable $iid of type String! was provided invalid value". Emitting a
quoted JSON string forces @set to keep it a string.

Usage: @set '{}' '.iid' "$(__gitlab_api__iid_var "$iid")"
DOC
__gitlab_api__iid_var() {
  @encode_string "$1"
}

:<<'DOC'
Read a sibling .graphql file. Mirrors graphql_load but resolves to the
folder-style barrel layout (siblings of api.sh) instead of the central
lib/graphql/<service>/ directory used by older clients.
DOC
__gitlab_api__load_graphql() {
  __gitlab_api__load_graphql__filepath="$__gitlab_api__GRAPHQL_DIR/$1.graphql"

  if [ ! -f "$__gitlab_api__load_graphql__filepath" ]; then
    error "GitLab GraphQL document not found: $__gitlab_api__load_graphql__filepath"
    return 1
  fi

  cat "$__gitlab_api__load_graphql__filepath"
}

:<<'DOC'
REST URL builder. Substitutes :placeholder: tokens against the values
read out of $options.
DOC
__gitlab_api__rest_url() {
  __gitlab_api__rest_url__project_id="$(__gitlab_api__project_id "$1")" || return 1

  __gitlab_api__rest_url__url="${__gitlab_api__BASE}${2}"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":project_id:" "$__gitlab_api__rest_url__project_id")"

  __gitlab_api__rest_url__tag_name="$(@get "$1" '.tag_name' '')"
  __gitlab_api__rest_url__release_id="$(@get "$1" '.release_id' '')"
  __gitlab_api__rest_url__label_id="$(@get "$1" '.label_id' '')"
  __gitlab_api__rest_url__filepath="$(@get "$1" '.filepath_encoded' '')"
  __gitlab_api__rest_url__sha="$(@get "$1" '.sha' '')"

  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":tag_name:" "$__gitlab_api__rest_url__tag_name")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":release_id:" "$__gitlab_api__rest_url__release_id")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":label_id:" "$__gitlab_api__rest_url__label_id")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":filepath:" "$__gitlab_api__rest_url__filepath")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":sha:" "$__gitlab_api__rest_url__sha")"

  echo "$__gitlab_api__rest_url__url"
}

:<<'DOC'
Runs a GraphQL operation against the GitLab endpoint with the given auth
opts. Centralizes the request boilerplate shared by every gitlab_* GraphQL
call so the call sites read as one line.
DOC
__gitlab_api__graphql() {
  graphql_request \
    "$__gitlab_api__GRAPHQL_ENDPOINT" \
    "$3" \
    "$1" \
    "$2"
}

:<<'DOC'
Fetches every page of a page/per_page REST endpoint and concatenates the
records into a single JSON array, stopping once a page returns fewer than
$limit. The endpoint must not already carry a query string; $4 is any extra
query the endpoint needs (e.g. "sort=asc"), spliced in beside the paging.
DOC
__gitlab_api__rest_paginate() {
  __gitlab_api__rest_paginate__endpoint="$1"
  __gitlab_api__rest_paginate__http_opts="$2"
  __gitlab_api__rest_paginate__limit="${3:-100}"
  __gitlab_api__rest_paginate__query="${4:-}"
  [ -z "$__gitlab_api__rest_paginate__query" ] \
    || __gitlab_api__rest_paginate__query="&${__gitlab_api__rest_paginate__query}"
  __gitlab_api__rest_paginate__page=1
  __gitlab_api__rest_paginate__all="$(@arr)"

  while true; do
    __gitlab_api__rest_paginate__result="$(http_get "${__gitlab_api__rest_paginate__endpoint}?page=${__gitlab_api__rest_paginate__page}&per_page=${__gitlab_api__rest_paginate__limit}${__gitlab_api__rest_paginate__query}" "$__gitlab_api__rest_paginate__http_opts")" || return 1
    __gitlab_api__rest_paginate__count="$(@len "$__gitlab_api__rest_paginate__result")"
    __gitlab_api__rest_paginate__all="$(@concat "$__gitlab_api__rest_paginate__all" "$__gitlab_api__rest_paginate__result")"

    [ "$__gitlab_api__rest_paginate__count" -lt "$__gitlab_api__rest_paginate__limit" ] && break
    __gitlab_api__rest_paginate__page=$((__gitlab_api__rest_paginate__page + 1))
  done

  printf '%s\n' "$__gitlab_api__rest_paginate__all"
}

:<<'DOC'
Creates a release on GitLab via GraphQL releaseCreate.

Usage: gitlab_create_release "$release_options"

  Required: tag_name, token
  Optional: name, body (-> description), ref

Note: GitLab does not support a "prerelease" boolean. The .prerelease
option in $release_options is silently ignored. Callers that need to
mark a release as preliminary should encode that in title/body.
DOC
gitlab_create_release() {
  __gitlab_create_release__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_create_release__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_create_release__tag_name="$(@get "$1" '.tag_name')"
  if ! @defined "$__gitlab_create_release__tag_name"; then
    error "Cannot create release. Missing tag_name."
    return 1
  fi

  __gitlab_create_release__name="$(@get "$1" '.name' '')"
  __gitlab_create_release__body="$(@get "$1" '.body' '')"
  __gitlab_create_release__ref="$(@get "$1" '.ref' '')"

  __gitlab_create_release__query="$(__gitlab_api__load_graphql 'create-release')" || return 1
  __gitlab_create_release__variables="$(@obj \
    '.projectPath' "$__gitlab_create_release__project_path" \
    '.tagName'     "$__gitlab_create_release__tag_name" \
    '.name'        "$__gitlab_create_release__name" \
    '.description' "$__gitlab_create_release__body" \
    '.ref'         "$__gitlab_create_release__ref"
  )"
  __gitlab_create_release__http_opts="$(__gitlab_api__http_opts "$__gitlab_create_release__token")"

  __gitlab_create_release__result="$(__gitlab_api__graphql "$__gitlab_create_release__query" "$__gitlab_create_release__variables" "$__gitlab_create_release__http_opts")" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_create_release__result" 'releaseCreate' || return 1

  # Emit a shape that looks Forgejo-ish so callers (like publish-release)
  # can keep reading `.id`. GitLab releases are keyed by tag_name, so we
  # surface that as both the id and tag_name fields.
  __gitlab_create_release__release="$(@get "$__gitlab_create_release__result" '.releaseCreate.release')"
  @set "$__gitlab_create_release__release" '.id' "$__gitlab_create_release__tag_name"
}

:<<'DOC'
Prints a link_type option word as GitLab's ReleaseAssetLinkType enum value:
the enum is upper case (OTHER, RUNBOOK, PACKAGE, IMAGE) and rejects the
lower-case word the options carry.

Usage: __gitlab_api__link_type_enum "other"   # -> OTHER
DOC
__gitlab_api__link_type_enum() {
  printf '%s' "$1" | tr '[:lower:]' '[:upper:]'
}

:<<'DOC'
Uploads a file as a release asset on GitLab. Two-step process: upload the
binary via the REST /uploads endpoint (which returns a URL), then attach
that URL to the release via the releaseAssetLinkCreate GraphQL mutation.

Usage: gitlab_upload_artifact "$upload_options"

  Required: tag_name (NOT release_id), filename, filepath, token
  Optional: link_type (default "other"; also "runbook", "package", "image"),
  given in lower case and sent to GitLab as its ReleaseAssetLinkType enum.
DOC
gitlab_upload_artifact() {
  __gitlab_upload_artifact__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_upload_artifact__filepath="$(@get "$1" '.filepath')"
  __gitlab_upload_artifact__filename="$(@get "$1" '.filename')"
  __gitlab_upload_artifact__tag_name="$(@get "$1" '.tag_name')"
  __gitlab_upload_artifact__link_type="$(@get "$1" '.link_type' 'other')"

  if ! @defined "$__gitlab_upload_artifact__filepath" \
    || ! @defined "$__gitlab_upload_artifact__filename"; then
    error "Incomplete file upload information. name: '$__gitlab_upload_artifact__filename', path: '$__gitlab_upload_artifact__filepath'"
    return 1
  fi
  if ! @defined "$__gitlab_upload_artifact__tag_name"; then
    error "Cannot upload asset. Missing tag_name (GitLab release links are keyed by tag)."
    return 1
  fi

  __gitlab_upload_artifact__upload_url="$(__gitlab_api__rest_url "$1" "$__gitlab_api__UPLOADS_ENDPOINT")" || return 1
  __gitlab_upload_artifact__http_opts="$(__gitlab_api__http_opts "$__gitlab_upload_artifact__token")"

  log "Uploading $__gitlab_upload_artifact__filename to GitLab project uploads..."
  __gitlab_upload_artifact__upload_response="$(http_upload "$__gitlab_upload_artifact__upload_url" "$__gitlab_upload_artifact__filepath" "$__gitlab_upload_artifact__http_opts")" || return 1

  # /uploads returns {markdown, url, alt, full_path}. We want the full URL
  # so the release asset link can be resolved from anywhere.
  __gitlab_upload_artifact__relative_url="$(@get "$__gitlab_upload_artifact__upload_response" '.url')"
  if ! @defined "$__gitlab_upload_artifact__relative_url"; then
    error "GitLab upload response did not include a .url field: $(@dump "$__gitlab_upload_artifact__upload_response")"
    return 1
  fi

  # /uploads.url is relative to the project. Prepend the base + project path
  # so the resulting asset URL is dereferenceable from any client.
  __gitlab_upload_artifact__project_path="$(__gitlab_api__project_path "$1")" || return 1
  __gitlab_upload_artifact__asset_url="${__gitlab_api__BASE}/${__gitlab_upload_artifact__project_path}${__gitlab_upload_artifact__relative_url}"

  __gitlab_upload_artifact__query="$(__gitlab_api__load_graphql 'create-release-asset-link')" || return 1
  __gitlab_upload_artifact__variables="$(@obj \
    '.projectPath' "$__gitlab_upload_artifact__project_path" \
    '.tagName'     "$__gitlab_upload_artifact__tag_name" \
    '.name'        "$__gitlab_upload_artifact__filename" \
    '.url'         "$__gitlab_upload_artifact__asset_url" \
    '.linkType'    "$(__gitlab_api__link_type_enum "$__gitlab_upload_artifact__link_type")"
  )"

  __gitlab_upload_artifact__result="$(__gitlab_api__graphql "$__gitlab_upload_artifact__query" "$__gitlab_upload_artifact__variables" "$__gitlab_upload_artifact__http_opts")" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_upload_artifact__result" 'releaseAssetLinkCreate' || return 1

  @get "$__gitlab_upload_artifact__result" '.releaseAssetLinkCreate.link'
}

:<<'DOC'
Fetches merge request metadata from GitLab. Returns a shape that matches
the Forgejo pull request response so forge-agnostic callers can stay
unchanged.

Usage: gitlab_get_review '{"review_number":1, "token":"xxx"}'

  review_number is the MR iid. owner/repo fall back to manifest.json.
DOC
gitlab_get_review() {
  __gitlab_get_review__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_get_review__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_get_review__iid="$(@get "$1" '.review_number')"
  if ! @defined "$__gitlab_get_review__iid"; then
    error "Cannot fetch code review. Missing review_number (MR iid)."
    return 1
  fi

  __gitlab_get_review__query="$(__gitlab_api__load_graphql 'get-merge-request')" || return 1
  __gitlab_get_review__variables="$(@obj \
    '.projectPath' "$__gitlab_get_review__project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$__gitlab_get_review__iid")"
  )"
  __gitlab_get_review__http_opts="$(__gitlab_api__http_opts "$__gitlab_get_review__token")"

  __gitlab_get_review__result="$(__gitlab_api__graphql "$__gitlab_get_review__query" "$__gitlab_get_review__variables" "$__gitlab_get_review__http_opts")" || return 1

  __gitlab_get_review__mr="$(@get "$__gitlab_get_review__result" '.project.mergeRequest')"
  if ! @defined "$__gitlab_get_review__mr"; then
    error "GitLab merge request !${__gitlab_get_review__iid} not found in ${__gitlab_get_review__project_path}"
    return 1
  fi

  @jq "$__gitlab_api__GRAPHQL_DIR/flatten_merge_request.jq" "$__gitlab_get_review__mr"
}

:<<'DOC'
Creates a merge request via GitLab GraphQL.

Usage: gitlab_create_review "$pull_request_options"

  pull_request_options must include .title, .head (sourceBranch),
  .base (targetBranch), and .token.
DOC
gitlab_create_review() {
  __gitlab_create_review__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_create_review__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_create_review__title="$(@get "$1" '.title')"
  __gitlab_create_review__head="$(@get "$1" '.head')"
  __gitlab_create_review__base="$(@get "$1" '.base' 'main')"
  __gitlab_create_review__body="$(@get "$1" '.body' '')"
  __gitlab_create_review__labels="$(@get "$1" '.labels' "$(@arr)")"
  __gitlab_create_review__assignees="$(@get "$1" '.assignees' "$(@arr)")"

  if ! @defined "$__gitlab_create_review__title" || ! @defined "$__gitlab_create_review__head"; then
    error "Cannot create merge request. Missing title or head (source branch)."
    return 1
  fi

  __gitlab_create_review__query="$(__gitlab_api__load_graphql 'create-merge-request')" || return 1
  __gitlab_create_review__variables="$(@obj \
    '.projectPath'  "$__gitlab_create_review__project_path" \
    '.title'        "$__gitlab_create_review__title" \
    '.sourceBranch' "$__gitlab_create_review__head" \
    '.targetBranch' "$__gitlab_create_review__base" \
    '.description'  "$__gitlab_create_review__body" \
    '.labels'       "$__gitlab_create_review__labels" \
    '.assigneeIds'  "$__gitlab_create_review__assignees"
  )"
  __gitlab_create_review__http_opts="$(__gitlab_api__http_opts "$__gitlab_create_review__token")"

  __gitlab_create_review__result="$(__gitlab_api__graphql "$__gitlab_create_review__query" "$__gitlab_create_review__variables" "$__gitlab_create_review__http_opts")" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_create_review__result" 'mergeRequestCreate' || return 1

  @get "$__gitlab_create_review__result" '.mergeRequestCreate.mergeRequest'
}

:<<'DOC'
Prints the merge-request iids referenced in the given commit-message text,
one per line. Recognizes GitLab's "See merge request <path>!<iid>" footer,
which GitLab writes into the merge commit of an accepted merge request.

Usage: gitlab_code_review_refs "$commit_text"
DOC
gitlab_code_review_refs() {
  printf '%s\n' "$1" \
    | grep -oiE 'merge request [^[:space:]]*![0-9]+' \
    | grep -oE '![0-9]+' \
    | tr -d '!' \
    || true
}

: <<'DOC'
Note id contract: every note this adaptor produces carries the gid the GitLab
GraphQL API returned, and every operation that accepts a note id — updateNote,
destroyNote — takes that gid unchanged. Callers must not parse, truncate, or
compare note ids; the id is an opaque token handed back verbatim.

  Example gid (illustrative, not a value to construct):
    gid://gitlab/DiffNote/4607

DiffNote and DiscussionNote are STI subclasses of Note. Their gids spell the
subclass name (gid://gitlab/DiffNote/..., gid://gitlab/DiscussionNote/...) and
the mutations accept all three interchangeably.
DOC

:<<'DOC'
Lists all notes (comments) on a GitLab issue, handling pagination.

Usage: gitlab_list_comments "$comment_options"

  comment_options must include .issue_number and .token.
DOC
gitlab_list_comments() {
  __gitlab_list_comments__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_list_comments__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_list_comments__iid="$(@get "$1" '.issue_number')"
  if ! @defined "$__gitlab_list_comments__iid"; then
    error "Cannot list comments. Missing issue_number (iid)."
    return 1
  fi

  __gitlab_list_comments__query="$(__gitlab_api__load_graphql 'list-issue-notes')" || return 1
  __gitlab_list_comments__variables="$(@obj \
    '.projectPath' "$__gitlab_list_comments__project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$__gitlab_list_comments__iid")"
  )"
  __gitlab_list_comments__http_opts="$(__gitlab_api__http_opts "$__gitlab_list_comments__token")"

  graphql_paginate \
    "$__gitlab_api__GRAPHQL_ENDPOINT" \
    "$__gitlab_list_comments__http_opts" \
    "$__gitlab_list_comments__query" \
    "$__gitlab_list_comments__variables" \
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
gitlab_create_comment() {
  __gitlab_create_comment__body="$2"

  __gitlab_create_comment__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_create_comment__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_create_comment__iid="$(@get "$1" '.issue_number')"
  if ! @defined "$__gitlab_create_comment__iid"; then
    error "Cannot create comment. Missing issue_number (iid)."
    return 1
  fi

  __gitlab_create_comment__http_opts="$(__gitlab_api__http_opts "$__gitlab_create_comment__token")"

  __gitlab_create_comment__id_query="$(__gitlab_api__load_graphql 'get-issue-id')" || return 1
  __gitlab_create_comment__variables="$(@obj \
    '.projectPath' "$__gitlab_create_comment__project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$__gitlab_create_comment__iid")"
  )"

  __gitlab_create_comment__result="$(__gitlab_api__graphql "$__gitlab_create_comment__id_query" "$__gitlab_create_comment__variables" "$__gitlab_create_comment__http_opts")" || return 1

  __gitlab_create_comment__issue_gid="$(@get "$__gitlab_create_comment__result" '.project.issue.id')"
  if ! @defined "$__gitlab_create_comment__issue_gid"; then
    error "Could not resolve GitLab issue GID for !${__gitlab_create_comment__iid} in ${__gitlab_create_comment__project_path}"
    return 1
  fi

  __gitlab_create_comment__create_query="$(__gitlab_api__load_graphql 'create-note')" || return 1
  __gitlab_create_comment__create_variables="$(@obj \
    '.noteableId' "$__gitlab_create_comment__issue_gid" \
    '.body'       "$__gitlab_create_comment__body"
  )"

  __gitlab_create_comment__create_result="$(__gitlab_api__graphql "$__gitlab_create_comment__create_query" "$__gitlab_create_comment__create_variables" "$__gitlab_create_comment__http_opts")" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_create_comment__create_result" 'createNote' || return 1

  @get "$__gitlab_create_comment__create_result" '.createNote.note'
}

:<<'DOC'
Creates a note on a GitLab merge request. Same workflow as the issue
variant but resolves the MR GID instead.

Usage: gitlab_create_mr_comment "$options" "$body"

  options must include .review_number (MR iid) and .token.
DOC
gitlab_create_mr_comment() {
  __gitlab_create_mr_comment__body="$2"

  __gitlab_create_mr_comment__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_create_mr_comment__project_path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_create_mr_comment__iid="$(@get "$1" '.review_number')"
  if ! @defined "$__gitlab_create_mr_comment__iid"; then
    error "Cannot create MR comment. Missing review_number (MR iid)."
    return 1
  fi

  __gitlab_create_mr_comment__http_opts="$(__gitlab_api__http_opts "$__gitlab_create_mr_comment__token")"

  __gitlab_create_mr_comment__id_query="$(__gitlab_api__load_graphql 'get-mr-id')" || return 1
  __gitlab_create_mr_comment__variables="$(@obj \
    '.projectPath' "$__gitlab_create_mr_comment__project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$__gitlab_create_mr_comment__iid")"
  )"

  __gitlab_create_mr_comment__result="$(__gitlab_api__graphql "$__gitlab_create_mr_comment__id_query" "$__gitlab_create_mr_comment__variables" "$__gitlab_create_mr_comment__http_opts")" || return 1

  __gitlab_create_mr_comment__mr_gid="$(@get "$__gitlab_create_mr_comment__result" '.project.mergeRequest.id')"
  if ! @defined "$__gitlab_create_mr_comment__mr_gid"; then
    error "Could not resolve GitLab MR GID for !${__gitlab_create_mr_comment__iid} in ${__gitlab_create_mr_comment__project_path}"
    return 1
  fi

  __gitlab_create_mr_comment__create_query="$(__gitlab_api__load_graphql 'create-note')" || return 1
  __gitlab_create_mr_comment__create_variables="$(@obj \
    '.noteableId' "$__gitlab_create_mr_comment__mr_gid" \
    '.body'       "$__gitlab_create_mr_comment__body"
  )"

  __gitlab_create_mr_comment__create_result="$(__gitlab_api__graphql "$__gitlab_create_mr_comment__create_query" "$__gitlab_create_mr_comment__create_variables" "$__gitlab_create_mr_comment__http_opts")" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_create_mr_comment__create_result" 'createNote' || return 1

  @get "$__gitlab_create_mr_comment__create_result" '.createNote.note'
}

:<<'DOC'
Lists all repository labels, handling pagination automatically.

Returns labels normalized to the Forgejo response shape (color without
leading '#') so labels/api.sh diff_labels works unchanged.

Usage: gitlab_list_labels "$label_options"
DOC
gitlab_list_labels() {
  __gitlab_list_labels__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_list_labels__endpoint="$(__gitlab_api__rest_url "$1" "$__gitlab_api__LABELS_ENDPOINT")" || return 1
  __gitlab_list_labels__http_opts="$(__gitlab_api__http_opts "$__gitlab_list_labels__token")"

  __gitlab_list_labels__all_labels="$(__gitlab_api__rest_paginate "$__gitlab_list_labels__endpoint" "$__gitlab_list_labels__http_opts")" || return 1

  # Reshape to forgejo-compatible records so diff_labels matches without
  # any forge-specific normalization.
  @jq "$__gitlab_api__GRAPHQL_DIR/flatten_labels.jq" "$__gitlab_list_labels__all_labels"
}

:<<'DOC'
Creates a label on the repository.

Usage: gitlab_create_label "$label_options" "$label_data"

  label_data is a JSON object with: name, color, description
  GitLab requires color to be hash-prefixed (#rrggbb); it is added
  automatically if missing.
DOC
gitlab_create_label() {
  __gitlab_create_label__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_create_label__endpoint="$(__gitlab_api__rest_url "$1" "$__gitlab_api__LABELS_ENDPOINT")" || return 1
  __gitlab_create_label__http_opts="$(__gitlab_api__http_opts "$__gitlab_create_label__token")"

  __gitlab_create_label__body="$(__gitlab_api__normalize_label_body "$2")"
  http_post "$__gitlab_create_label__endpoint" "$__gitlab_create_label__body" "$__gitlab_create_label__http_opts"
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
gitlab_edit_label() {
  __gitlab_edit_label__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_edit_label__endpoint="$(__gitlab_api__rest_url "$1" "$__gitlab_api__LABEL_ENDPOINT")" || return 1
  __gitlab_edit_label__http_opts="$(__gitlab_api__http_opts "$__gitlab_edit_label__token")"

  __gitlab_edit_label__is_archived="$(@get "$2" '.is_archived' 'false')"
  if [ "$__gitlab_edit_label__is_archived" = "true" ]; then
    http_delete "$__gitlab_edit_label__endpoint" "$__gitlab_edit_label__http_opts"
    return $?
  fi

  __gitlab_edit_label__body="$(__gitlab_api__normalize_label_body "$2")"
  http_put "$__gitlab_edit_label__endpoint" "$__gitlab_edit_label__body" "$__gitlab_edit_label__http_opts"
}

__gitlab_api__normalize_label_body() {
  __gitlab_api__normalize_label_body__name="$(@get "$1" '.name' '')"
  __gitlab_api__normalize_label_body__color="$(@get "$1" '.color' '')"
  __gitlab_api__normalize_label_body__description="$(@get "$1" '.description' '')"

  if @defined "$__gitlab_api__normalize_label_body__color"; then
    case "$__gitlab_api__normalize_label_body__color" in
      "#"*) ;;
      *) __gitlab_api__normalize_label_body__color="#${__gitlab_api__normalize_label_body__color}" ;;
    esac
  fi

  __gitlab_api__normalize_label_body__payload="$(@obj \
    '.name'        "$__gitlab_api__normalize_label_body__name" \
    '.color'       "$__gitlab_api__normalize_label_body__color" \
    '.description' "$__gitlab_api__normalize_label_body__description"
  )"

  # Strip empties so PATCH-like partial updates don't clobber unset fields.
  @dump "$__gitlab_api__normalize_label_body__payload" 'with_entries(select(.value != "" and .value != null))'
}

:<<'DOC'
Lists all non-archived projects in a GitLab group, handling pagination.

Returns projects shaped like the Forgejo response (name, full_name,
archived, html_url, etc.) so callers can stay forge-agnostic.

Usage: gitlab_list_org_repos "$org_options"
DOC
gitlab_list_org_repos() {
  __gitlab_list_org_repos__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_list_org_repos__org="$(@get "$1" '.org')"
  if ! @defined "$__gitlab_list_org_repos__org"; then
    error "Cannot list group projects. Missing org."
    return 1
  fi

  __gitlab_list_org_repos__query="$(__gitlab_api__load_graphql 'list-group-projects')" || return 1
  __gitlab_list_org_repos__variables="$(@obj '.groupPath' "$__gitlab_list_org_repos__org")"
  __gitlab_list_org_repos__http_opts="$(__gitlab_api__http_opts "$__gitlab_list_org_repos__token")"

  __gitlab_list_org_repos__all_nodes="$(
    graphql_paginate \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$__gitlab_list_org_repos__http_opts" \
      "$__gitlab_list_org_repos__query" \
      "$__gitlab_list_org_repos__variables" \
      '.group.projects'
  )" || return 1

  @jq "$__gitlab_api__GRAPHQL_DIR/flatten_group_projects.jq" "$__gitlab_list_org_repos__all_nodes"
}

:<<'DOC'
The GitLab project's default branch. GitLab CI provides it as CI_DEFAULT_BRANCH;
outside CI, fall back to the repository's default branch from git.

Usage: gitlab_default_branch   # -> main
DOC
gitlab_default_branch() {
  printf '%s\n' "${CI_DEFAULT_BRANCH:-$(git_default_branch)}"
}

:<<'DOC'
The iid of the merge request this pipeline is building, or nothing when it is
building a branch.

GitLab sets CI_MERGE_REQUEST_IID only on merge-request pipelines, so its presence
is what distinguishes the two, and the iid is the useful form of that answer.

Usage:
  review="$(forge_current_review)"    # -> 136, or ""
  review="$(gitlab_current_review)"
DOC
gitlab_current_review() {
  printf '%s\n' "${CI_MERGE_REQUEST_IID:-}"
}

:<<'DOC'
The commit range this pipeline was triggered for, or nothing when there is no
baseline to compare against.

GitLab gives both ends directly: CI_COMMIT_BEFORE_SHA is what the ref pointed at
before the push, all zeros on the first one. CI_COMMIT_SHA is unset outside CI,
where HEAD is the honest reading of "as far as the range goes".

Usage: range="$(gitlab_pushed_range)"   # -> abc123..def456, or ""
DOC
gitlab_pushed_range() {
  __forge_base__range "${CI_COMMIT_BEFORE_SHA:-}" "${CI_COMMIT_SHA:-HEAD}"
}

:<<'DOC'
The labels of the merge request this pipeline is building, as a struct array of
label names. Empty when the merge request carries none, which is why callers
establish context with gitlab_current_review first rather than reading emptiness
as absence.

GitLab supplies them comma-separated in CI_MERGE_REQUEST_LABELS. Names come back
de-duplicated and sorted; labels are consumed as a set, so order carries no
meaning.

Usage:
  forge_review_labels    # -> ["area/cli","type/fix"]
  gitlab_review_labels
DOC
gitlab_review_labels() {
  @unique "$(@split "${CI_MERGE_REQUEST_LABELS:-}" ",")"
}

:<<'DOC'
Adds and removes labels on a merge request in one update, leaving every other
label as it is. ADD and REMOVE are struct arrays of label names; an empty one
is left out of the request, and when both are empty nothing is sent.

A name the project has not defined is dropped by GitLab without a word, so a
caller that wants a label to stick has the project define it first (action
forge sync-labels).

Usage: gitlab_reconcile_review_labels "$options" "$add" "$remove"
DOC
gitlab_reconcile_review_labels() {
  __gitlab_reconcile_review_labels__options="$(__gitlab_api__normalize_review_options "$1")"
  __gitlab_reconcile_review_labels__token="$(__gitlab_api__validate_token "$__gitlab_reconcile_review_labels__options")" || return 1

  __gitlab_reconcile_review_labels__iid="$(@get "$__gitlab_reconcile_review_labels__options" '.review_number')"
  if ! @defined "$__gitlab_reconcile_review_labels__iid"; then
    error "gitlab_reconcile_review_labels: missing review_number (MR iid)"
    return 1
  fi

  __gitlab_reconcile_review_labels__body="$(__gitlab_api__label_change_body "$2" "$3")"
  if [ "$(@len "$(@keys "$__gitlab_reconcile_review_labels__body")")" -eq 0 ]; then
    return 0
  fi

  __gitlab_reconcile_review_labels__project_id="$(__gitlab_api__project_id "$__gitlab_reconcile_review_labels__options")" || return 1
  __gitlab_reconcile_review_labels__endpoint="$(gitlab_api_base)/api/v4/projects/${__gitlab_reconcile_review_labels__project_id}/merge_requests/${__gitlab_reconcile_review_labels__iid}"
  __gitlab_reconcile_review_labels__http_opts="$(__gitlab_api__http_opts "$__gitlab_reconcile_review_labels__token")"

  http_put \
    "$__gitlab_reconcile_review_labels__endpoint" \
    "$__gitlab_reconcile_review_labels__body" \
    "$__gitlab_reconcile_review_labels__http_opts"
}

:<<'DOC'
The body of a label change: add_labels and remove_labels as the comma-separated
lists GitLab reads, each present only when it names something.

  __gitlab_api__label_change_body '["role/platform"]' '[]'  ->  {"add_labels":"role/platform"}
DOC
__gitlab_api__label_change_body() {
  __gitlab_api__label_change_body__out="$(@obj)"
  __gitlab_api__label_change_body__add="$(@join "$1" ",")"
  __gitlab_api__label_change_body__remove="$(@join "$2" ",")"

  if @defined "$__gitlab_api__label_change_body__add"; then
    __gitlab_api__label_change_body__out="$(
      @set "$__gitlab_api__label_change_body__out" '.add_labels' "$__gitlab_api__label_change_body__add"
    )"
  fi
  if @defined "$__gitlab_api__label_change_body__remove"; then
    __gitlab_api__label_change_body__out="$(
      @set "$__gitlab_api__label_change_body__out" '.remove_labels' "$__gitlab_api__label_change_body__remove"
    )"
  fi

  printf '%s\n' "$__gitlab_api__label_change_body__out"
}

:<<'DOC'
Lists the code reviews (GitLab merge requests) merged into a branch at or after
an ISO timestamp, flattened to records shaped:

  [{iid, merged_at, labels:[title...]}]

GraphQL-first: paginate project.mergeRequests via graphql_paginate, then flatten
with flatten_merged_mrs.jq. Token comes from the active forge admin token via the
options blob.

Args:
  $1 since    ISO-8601 timestamp (the last tag's date); only code reviews
              merged at or after it are returned. Empty selects every merged
              code review (no prior tag -- aggregate from genesis).
  $2 branch   Target branch whose merged code reviews to list.

Usage:
  forge_merged_reviews_since "$since" "$branch"
  gitlab_merged_reviews_since "$since" "$branch"
DOC
gitlab_merged_reviews_since() {
  __gitlab_merged_crs__since="$1"
  __gitlab_merged_crs__branch="$2"

  # Token-only options: leave owner/repo unset so __gitlab_api__project_path
  # resolves the (subgroup-correct) path from CI_PROJECT_PATH / the git remote
  # rather than the flat manifest identity -- same reasoning as
  # __gitlab_api__normalize_review_options.
  __gitlab_merged_crs__options="$(@set "$(@obj)" '.token' "${FORGE_ADMIN_TOKEN:-}")"
  __gitlab_merged_crs__token="$(__gitlab_api__validate_token "$__gitlab_merged_crs__options")" || return 1
  __gitlab_merged_crs__path="$(__gitlab_api__project_path "$__gitlab_merged_crs__options")" || return 1

  __gitlab_merged_crs__query="$(__gitlab_api__load_graphql 'list-merged-mrs')" || return 1
  __gitlab_merged_crs__variables="$(@set "$(@obj)" \
    '.fullPath' "$__gitlab_merged_crs__path" \
    '.branch' "$__gitlab_merged_crs__branch" \
    '.since' "$(__gitlab_api__since_var "$__gitlab_merged_crs__since")")"
  __gitlab_merged_crs__http_opts="$(__gitlab_api__http_opts "$__gitlab_merged_crs__token")"

  __gitlab_merged_crs__nodes="$(
    graphql_paginate \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$__gitlab_merged_crs__http_opts" \
      "$__gitlab_merged_crs__query" \
      "$__gitlab_merged_crs__variables" \
      '.project.mergeRequests'
  )" || return 1

  @jq "$__gitlab_api__GRAPHQL_DIR/flatten_merged_mrs.jq" "$__gitlab_merged_crs__nodes" \
    --arg since "$__gitlab_merged_crs__since"
}

: <<'DOC'
Encodes the optional $since timestamp as a GraphQL variable value: the raw ISO
string when present, or JSON null when empty (no prior tag) so the optional Time
arg is omitted rather than sent as an invalid empty string.
DOC
__gitlab_api__since_var() {
  if [ -z "$1" ]; then
    printf 'null'
    return
  fi
  @encode_string "$1"
}

: <<'DOC'
Encodes the optional branch filter as a GraphQL variable value: a one-element
list when a branch is named, or JSON null when empty, so sourceBranches is
omitted rather than sent as a list containing an empty string (which matches no
branch instead of every branch).
DOC
__gitlab_api__branches_var() {
  if [ -z "$1" ]; then
    printf 'null'
    return
  fi
  @arr "$1"
}

:<<'DOC'
The open merge requests whose reviewers asked for changes and have not been
asked to look again, flattened to records shaped:

  [{iid, url, branch, draft, reviewers:[username...]}]

Every open merge request in the project is considered, whoever wrote it.

Usage:
  forge_reviews_awaiting_author "$review_options"
  gitlab_reviews_awaiting_author "$review_options"

  review_options must include .token; .branch scopes the answer to one source
  branch and selects every open merge request when empty.
DOC
gitlab_reviews_awaiting_author() {
  __gitlab_awaiting_author__token="$(__gitlab_api__validate_token "$1")" || return 1
  __gitlab_awaiting_author__path="$(__gitlab_api__project_path "$1")" || return 1

  __gitlab_awaiting_author__query="$(__gitlab_api__load_graphql 'list-mrs-awaiting-author')" || return 1
  __gitlab_awaiting_author__variables="$(@obj \
    '.fullPath' "$__gitlab_awaiting_author__path" \
    '.branches' "$(__gitlab_api__branches_var "$(@get "$1" '.branch' '')")"
  )"

  __gitlab_awaiting_author__http_opts="$(__gitlab_api__http_opts "$__gitlab_awaiting_author__token")"
  __gitlab_awaiting_author__http_opts="$(__forge_base__with_budget "$__gitlab_awaiting_author__http_opts" "$1")"

  __gitlab_awaiting_author__nodes="$(
    graphql_paginate \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$__gitlab_awaiting_author__http_opts" \
      "$__gitlab_awaiting_author__query" \
      "$__gitlab_awaiting_author__variables" \
      '.project.mergeRequests'
  )" || return 1

  @jq "$__gitlab_api__GRAPHQL_DIR/flatten_mrs_awaiting_author.jq" "$__gitlab_awaiting_author__nodes"
}

:<<'DOC'
Hands a merge request back to a reviewer, clearing their changes-requested
state.

GitLab spells this as the /request_review quick action rather than a field on
the merge request, so the request is a note whose whole body is the action.

Usage: gitlab_request_review "$review_options"

  review_options must include .review_number (MR iid), .reviewer (username), and
  .token.
DOC
gitlab_request_review() {
  __gitlab_request_review__reviewer="$(@get "$1" '.reviewer')"
  if ! @defined "$__gitlab_request_review__reviewer"; then
    error "Cannot request review. Missing reviewer username."
    return 1
  fi

  gitlab_create_mr_comment \
    "$(__gitlab_api__normalize_review_options "$1")" \
    "/request_review @$__gitlab_request_review__reviewer"
}

:<<'DOC'
Prints the reference a merge request is written as in prose and commit
messages: its iid behind a bang.

Usage: gitlab_review_ref 12  # -> !12
DOC
gitlab_review_ref() {
  printf '!%s\n' "$1"
}

:<<'DOC'
A username as a GitLab mention: the markup that makes GitLab notify that user.

Usage: gitlab_mention "jerrod"   # -> @jerrod
DOC
gitlab_mention() {
  printf '@%s\n' "$1"
}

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
gitlab_get_raw_file() {
  __gitlab_get_raw_file__ref="${3:-HEAD}"

  __gitlab_get_raw_file__token="$(__gitlab_api__validate_token "$1")" || return 1

  # GitLab's file path segment must be URL-encoded (slashes become %2F).
  __gitlab_get_raw_file__encoded_path="$(__gitlab_api__url_encode "$2")"
  __gitlab_get_raw_file__opts_with_path="$(@set "$1" '.filepath_encoded' "$__gitlab_get_raw_file__encoded_path")"

  __gitlab_get_raw_file__endpoint="$(__gitlab_api__rest_url "$__gitlab_get_raw_file__opts_with_path" "$__gitlab_api__RAW_FILE_ENDPOINT")" || return 1
  __gitlab_get_raw_file__endpoint="${__gitlab_get_raw_file__endpoint}?ref=${__gitlab_get_raw_file__ref}"
  __gitlab_get_raw_file__http_opts="$(__gitlab_api__http_opts "$__gitlab_get_raw_file__token")"

  http_get "$__gitlab_get_raw_file__endpoint" "$__gitlab_get_raw_file__http_opts"
}

:<<'DOC'
Minimal URL-encoder for path segments. Encodes characters that are
unsafe in URL segments according to RFC 3986; in particular `/`.
DOC
__gitlab_api__url_encode() {
  __gitlab_api__url_encode__rest="$1"
  __gitlab_api__url_encode__encoded=""

  # Peel one character per iteration with parameter expansion (POSIX sh
  # has no string indexing).
  while [ -n "$__gitlab_api__url_encode__rest" ]; do
    __gitlab_api__url_encode__char="$(printf '%.1s' "$__gitlab_api__url_encode__rest")"
    __gitlab_api__url_encode__rest="${__gitlab_api__url_encode__rest#?}"

    case "$__gitlab_api__url_encode__char" in
      [a-zA-Z0-9.~_-]) __gitlab_api__url_encode__encoded="${__gitlab_api__url_encode__encoded}${__gitlab_api__url_encode__char}" ;;
      *) __gitlab_api__url_encode__encoded="${__gitlab_api__url_encode__encoded}$(printf '%%%02X' "'$__gitlab_api__url_encode__char")" ;;
    esac
  done

  printf '%s' "$__gitlab_api__url_encode__encoded"
}

:<<'DOC'
GitLab GraphQL returns user errors as a `.errors` array on the mutation
payload (separate from the top-level GraphQL .errors that graphql_request
already handles). Surface them with the operation name for debugging.
DOC
__gitlab_api__check_mutation_errors() {
  __gitlab_api__check_mutation_errors__errors="$(@get "$1" ".${2}.errors" "$(@arr)")"
  __gitlab_api__check_mutation_errors__count="$(@len "$__gitlab_api__check_mutation_errors__errors")"

  if [ "$__gitlab_api__check_mutation_errors__count" -gt 0 ]; then
    error "GitLab ${2} mutation failed: $(@join "$__gitlab_api__check_mutation_errors__errors" "; ")"
    return 1
  fi
}

: <<'DOC'
Canonicalize the caller's options so every PR-comment function sees a
consistent set of keys regardless of which subset the caller populated.

.review_number and .issue_number are coalesced to whichever was supplied (PR
first), so downstream code can read either key without caring which the
caller set. Owner/repo are passed through when present but never backfilled
from the manifest — the flat manifest identity would collapse a nested
project path like group/sub/repo to group/repo, shadowing the subgroup-
correct fallback chain in __gitlab_api__project_path.

Usage: __gitlab_api__normalize_review_options "$options"
DOC
__gitlab_api__normalize_review_options() {
  __gitlab_api__normalize_review_options__pr_num="$(@get "$1" '.review_number' '')"
  __gitlab_api__normalize_review_options__issue_num="$(@get "$1" '.issue_number' '')"

  __gitlab_api__normalize_review_options__chosen="$__gitlab_api__normalize_review_options__pr_num"
  [ -z "$__gitlab_api__normalize_review_options__chosen" ] && __gitlab_api__normalize_review_options__chosen="$__gitlab_api__normalize_review_options__issue_num"

  __gitlab_api__normalize_review_options__owner="$(@get "$1" '.owner' '')"
  __gitlab_api__normalize_review_options__repo="$(@get "$1" '.repo' '')"

  @set "$1" \
    '.review_number'    "$__gitlab_api__normalize_review_options__chosen" \
    '.issue_number' "$__gitlab_api__normalize_review_options__chosen" \
    '.owner'        "$__gitlab_api__normalize_review_options__owner" \
    '.repo'         "$__gitlab_api__normalize_review_options__repo"
}

:<<'DOC'
Lists the notes on a merge request, oldest first, with each note carrying the
gid the API returned and a .type field for reply detection.

Usage: gitlab_list_review_comments "$options"

  options must include .review_number (MR iid) and .token.
DOC
gitlab_list_review_comments() {
  __gitlab_list_review_comments__options="$(__gitlab_api__normalize_review_options "$1")"
  __gitlab_list_review_comments__token="$(__gitlab_api__validate_token "$__gitlab_list_review_comments__options")" || return 1
  __gitlab_list_review_comments__project_path="$(__gitlab_api__project_path "$__gitlab_list_review_comments__options")" || return 1

  __gitlab_list_review_comments__iid="$(@get "$__gitlab_list_review_comments__options" '.review_number')"
  if ! @defined "$__gitlab_list_review_comments__iid"; then
    error "gitlab_list_review_comments: missing review_number (MR iid)"
    return 1
  fi

  __gitlab_list_review_comments__query="$(__gitlab_api__load_graphql 'list-mr-notes')" || return 1
  __gitlab_list_review_comments__variables="$(@obj \
    '.projectPath' "$__gitlab_list_review_comments__project_path" \
    '.iid'         "$(__gitlab_api__iid_var "$__gitlab_list_review_comments__iid")"
  )"
  __gitlab_list_review_comments__http_opts="$(__gitlab_api__http_opts "$__gitlab_list_review_comments__token")"

  __gitlab_list_review_comments__notes="$(
    graphql_paginate \
      "$__gitlab_api__GRAPHQL_ENDPOINT" \
      "$__gitlab_list_review_comments__http_opts" \
      "$__gitlab_list_review_comments__query" \
      "$__gitlab_list_review_comments__variables" \
      '.project.mergeRequest.notes'
  )" || return 1

  @jq "$__gitlab_api__GRAPHQL_DIR/flatten_mr_notes.jq" "$__gitlab_list_review_comments__notes"
}

:<<'DOC'
Prints true when the comment is a reply to another, false otherwise.

GitLab threads replies, so this is structural rather than a guess: a note
carries type "DiscussionNote" exactly when it belongs to a thread, and a
standalone note carries no type at all.

The thread's opening note is a DiscussionNote too, so this reads nearer to
"belongs to a conversation" than "is not the first thing said in one". That is
the useful sense for callers, who ask in order to tell whether a quotation in
the body is the author's own or an echo of what they are answering.

Usage: gitlab_comment_is_reply "$comment"
DOC
gitlab_comment_is_reply() {
  @succeeds [ "$(@get "$1" '.type' '')" = "DiscussionNote" ]
}

gitlab_create_review_comment() {
  gitlab_create_mr_comment "$(__gitlab_api__normalize_review_options "$1")" "$2"
}

:<<'DOC'
Replaces the body of an existing note on a merge request.

The note is addressed by its gid (.comment_id), so neither the project path
nor the MR iid is sent to the API — the gid is globally unique.

Usage: gitlab_update_review_comment "$options" "$body"

  options must include .comment_id (note gid) and .token.
DOC
gitlab_update_review_comment() {
  __gitlab_update_review_comment__options="$(__gitlab_api__normalize_review_options "$1")"
  __gitlab_update_review_comment__token="$(__gitlab_api__validate_token "$__gitlab_update_review_comment__options")" || return 1

  __gitlab_update_review_comment__note_id="$(@get "$__gitlab_update_review_comment__options" '.comment_id')"
  if ! @defined "$__gitlab_update_review_comment__note_id"; then
    error "gitlab_update_review_comment: missing comment_id (note gid)"
    return 1
  fi

  __gitlab_update_review_comment__query="$(__gitlab_api__load_graphql 'update-note')" || return 1
  __gitlab_update_review_comment__variables="$(@obj \
    '.noteId' "$__gitlab_update_review_comment__note_id" \
    '.body'   "$2"
  )"
  __gitlab_update_review_comment__http_opts="$(__gitlab_api__http_opts "$__gitlab_update_review_comment__token")"

  __gitlab_update_review_comment__result="$(
    __gitlab_api__graphql \
      "$__gitlab_update_review_comment__query" \
      "$__gitlab_update_review_comment__variables" \
      "$__gitlab_update_review_comment__http_opts"
  )" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_update_review_comment__result" 'updateNote' || return 1

  @get "$__gitlab_update_review_comment__result" '.updateNote.note'
}

:<<'DOC'
Removes a note from a merge request.

The note is addressed by its gid (.comment_id), so neither the project path
nor the MR iid is sent to the API — the gid is globally unique.

Usage: gitlab_delete_review_comment "$options"

  options must include .comment_id (note gid) and .token.
DOC
gitlab_delete_review_comment() {
  __gitlab_delete_review_comment__options="$(__gitlab_api__normalize_review_options "$1")"
  __gitlab_delete_review_comment__token="$(__gitlab_api__validate_token "$__gitlab_delete_review_comment__options")" || return 1

  __gitlab_delete_review_comment__note_id="$(@get "$__gitlab_delete_review_comment__options" '.comment_id')"
  if ! @defined "$__gitlab_delete_review_comment__note_id"; then
    error "gitlab_delete_review_comment: missing comment_id (note gid)"
    return 1
  fi

  __gitlab_delete_review_comment__query="$(__gitlab_api__load_graphql 'destroy-note')" || return 1
  __gitlab_delete_review_comment__variables="$(@obj \
    '.noteId' "$__gitlab_delete_review_comment__note_id"
  )"
  __gitlab_delete_review_comment__http_opts="$(__gitlab_api__http_opts "$__gitlab_delete_review_comment__token")"

  __gitlab_delete_review_comment__result="$(
    __gitlab_api__graphql \
      "$__gitlab_delete_review_comment__query" \
      "$__gitlab_delete_review_comment__variables" \
      "$__gitlab_delete_review_comment__http_opts"
  )" || return 1

  __gitlab_api__check_mutation_errors "$__gitlab_delete_review_comment__result" 'destroyNote'
}

:<<'DOC'
Maps the adaptor-neutral {title, body} onto GitLab's REST field names, dropping
whatever the caller left out so a PUT never blanks a field it was not given.

Usage: __gitlab_api__merge_request_update_body "$options"
DOC
__gitlab_api__merge_request_update_body() {
  __gitlab_api__merge_request_update_body__title="$(@get "$1" '.title')"
  __gitlab_api__merge_request_update_body__body="$(@get "$1" '.body')"
  __gitlab_api__merge_request_update_body__out="$(@obj)"

  if @defined "$__gitlab_api__merge_request_update_body__title"; then
    __gitlab_api__merge_request_update_body__out="$(
      @set \
        "$__gitlab_api__merge_request_update_body__out" \
        '.title' \
        "$__gitlab_api__merge_request_update_body__title"
    )"
  fi

  if @defined "$__gitlab_api__merge_request_update_body__body"; then
    __gitlab_api__merge_request_update_body__out="$(
      @set \
        "$__gitlab_api__merge_request_update_body__out" \
        '.description' \
        "$__gitlab_api__merge_request_update_body__body"
    )"
  fi

  printf '%s\n' "$__gitlab_api__merge_request_update_body__out"
}

:<<'DOC'
Updates a merge request's title, description, or both.

Usage: gitlab_update_review "$options"

  options must include .review_number (MR iid) and .token, plus at least one of
  .title and .body.

An empty field means "leave this alone", not "clear it", because
forge_new_review_options pre-fills both with "" -- so updating only the
description would otherwise blank the title. Clearing a field is therefore not
expressible here, which no caller has wanted.
DOC
gitlab_update_review() {
  __gitlab_update_review__options="$(__gitlab_api__normalize_review_options "$1")"
  __gitlab_update_review__token="$(__gitlab_api__validate_token "$__gitlab_update_review__options")" || return 1

  __gitlab_update_review__iid="$(@get "$__gitlab_update_review__options" '.review_number')"
  if ! @defined "$__gitlab_update_review__iid"; then
    error "gitlab_update_review: missing review_number (MR iid)"
    return 1
  fi

  __gitlab_update_review__body="$(__gitlab_api__merge_request_update_body "$__gitlab_update_review__options")"
  if [ "$(@len "$(@keys "$__gitlab_update_review__body")")" -eq 0 ]; then
    error "gitlab_update_review: nothing to update (expected title or body)"
    return 1
  fi

  __gitlab_update_review__project_id="$(__gitlab_api__project_id "$__gitlab_update_review__options")" || return 1
  __gitlab_update_review__endpoint="$(gitlab_api_base)/api/v4/projects/${__gitlab_update_review__project_id}/merge_requests/${__gitlab_update_review__iid}"
  __gitlab_update_review__http_opts="$(__gitlab_api__http_opts "$__gitlab_update_review__token")"

  http_put \
    "$__gitlab_update_review__endpoint" \
    "$__gitlab_update_review__body" \
    "$__gitlab_update_review__http_opts"
}

:<<'DOC'
Implements <forge>_run_status (lib/forge/base.sh). GitLab answers both
questions from the commit itself: a commit it does not hold is a 404, and one
it holds carries its latest pipeline, or none.

Usage: gitlab_run_status "$run_options"
DOC
gitlab_run_status() {
  __gitlab_run_status__endpoint="$(__gitlab_api__rest_url "$1" "$__gitlab_api__COMMIT_ENDPOINT")" || return 1
  __gitlab_run_status__auth="$(__forge_base__auth_header Bearer "$(@get "$1" '.token' '')")"
  __gitlab_run_status__http_opts="$(@patch "$(@obj)" '.auth' "$__gitlab_run_status__auth")"

  __gitlab_run_status__commit="$(__forge_base__probe "$__gitlab_run_status__endpoint" "$__gitlab_run_status__http_opts")" || return 1
  if ! @defined "$__gitlab_run_status__commit"; then
    __forge_base__not_carried
    return 0
  fi

  @jq "$__gitlab_api__GRAPHQL_DIR/run_status.jq" "$__gitlab_run_status__commit"
}
