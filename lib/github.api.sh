#!/usr/bin/env bash

:<<'DOC'
GitHub API client for releases.
Mirrors the interface of forgejo.api.sh but targets api.github.com.
DOC

import "$SHELLOPS_DIR/lib/manifest.api.sh"

__github_api__BASE="https://api.github.com"
__github_api__UPLOAD_BASE="https://uploads.github.com"
__github_api__RELEASE_ENDPOINT="/repos/:owner:/:repo:/releases"
__github_api__UPLOAD_ENDPOINT="/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"
__github_api__DISPATCH_ENDPOINT="/repos/:owner:/:repo:/actions/workflows/:workflow:/dispatches"
__github_api__TAG_REF_ENDPOINT="/repos/:owner:/:repo:/git/ref/tags/:tag:"

function new_github_release_options() {
  jset "{}" \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false \
    '.token'      ""
}

function new_github_upload_options() {
  jset "{}" \
    '.owner'        "$(manifest_get org)" \
    '.repo'         "$(manifest_get repo)" \
    '.release_id'   "" \
    '.filename'     "" \
    '.filepath'     "" \
    '.token'        ""
}

function __github_api__release_endpoint() {
  local options="$1"
  local owner repo endpoint

  owner="$(jget "$options" '.owner')"
  repo="$(jget "$options" '.repo')"

  endpoint="${__github_api__BASE}${__github_api__RELEASE_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  echo "$endpoint"
}

function __github_api__upload_endpoint() {
  local options="$1"
  local owner repo release_id filename endpoint

  owner="$(jget "$options" '.owner')"
  repo="$(jget "$options" '.repo')"
  release_id="$(jget "$options" '.release_id')"
  filename="$(jget "$options" '.filename')"

  endpoint="${__github_api__UPLOAD_BASE}${__github_api__UPLOAD_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  endpoint="${endpoint//:release_id:/$release_id}"
  endpoint="${endpoint//:filename:/$filename}"
  echo "$endpoint"
}

function __github_api__release_body() {
  local options="$1"
  jdump "$options" "{tag_name,name,body,prerelease}"
}

:<<'DOC'
Creates a release via the GitHub API.

Usage: github_create_release "$release_options"
DOC
function github_create_release() {
  local options="$1"
  local endpoint token body result

  token="$(jget "$options" '.token')"
  if [[ -z "$token" ]]; then
    error "No authorization token set"
    return 1
  fi

  endpoint="$(__github_api__release_endpoint "$options")"
  body="$(__github_api__release_body "$options")"

  result="$(
    curl -s -X POST \
      -H "Accept: application/vnd.github+json" \
      -H "Content-Type: application/json" \
      -H "Authorization: Bearer $token" \
      --data "$body" \
      "$endpoint"
  )"

  echo "$result"
}

:<<'DOC'
Uploads a file as a release asset on GitHub.
GitHub uses binary upload with Content-Type header instead of multipart form.

Usage: github_upload_artifact "$upload_options"
DOC
function github_upload_artifact() {
  local options="$1"
  local filepath filename token endpoint result

  filepath="$(jget "$options" '.filepath')"
  filename="$(jget "$options" '.filename')"
  token="$(jget "$options" '.token')"

  if [[ -z "$filepath" || -z "$filename" ]]; then
    error "Incomplete file upload information. name: '$filename', path: '$filepath'"
    return 1
  fi

  if [[ -z "$token" ]]; then
    error "No authorization token set"
    return 1
  fi

  endpoint="$(__github_api__upload_endpoint "$options")"

  result="$(
    curl -s -X POST \
      -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer $token" \
      -H "Content-Type: application/octet-stream" \
      --data-binary "@$filepath" \
      "$endpoint"
  )"

  echo "$result"
}

# ==========================================================================
# Workflow Dispatch
# ==========================================================================

function new_github_dispatch_options() {
  jset "{}" \
    '.owner'    "$(manifest_get org)" \
    '.repo'     "$(manifest_get repo)" \
    '.workflow' "" \
    '.ref'      "" \
    '.token'    ""
}

function __github_api__dispatch_endpoint() {
  local options="$1"
  local owner repo workflow endpoint

  owner="$(jget "$options" '.owner')"
  repo="$(jget "$options" '.repo')"
  workflow="$(jget "$options" '.workflow')"

  endpoint="${__github_api__BASE}${__github_api__DISPATCH_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  endpoint="${endpoint//:workflow:/$workflow}"
  echo "$endpoint"
}

:<<'DOC'
Dispatches a GitHub Actions workflow on a given ref.

Usage: github_dispatch_workflow "$dispatch_options"
DOC
function github_dispatch_workflow() {
  local options="$1"
  local token endpoint ref

  token="$(jget "$options" '.token')"
  if [[ -z "$token" ]]; then
    error "No authorization token set"
    return 1
  fi

  ref="$(jget "$options" '.ref')"
  endpoint="$(__github_api__dispatch_endpoint "$options")"

  curl -s -X POST \
    -H "Authorization: Bearer $token" \
    -H "Accept: application/vnd.github+json" \
    "$endpoint" \
    -d "{\"ref\": \"${ref}\"}"
}

# ==========================================================================
# Repository Queries
# ==========================================================================

function new_github_repo_options() {
  jset "{}" \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.tag'   "" \
    '.token' ""
}

function __github_api__tag_ref_endpoint() {
  local options="$1"
  local owner repo tag endpoint

  owner="$(jget "$options" '.owner')"
  repo="$(jget "$options" '.repo')"
  tag="$(jget "$options" '.tag')"

  endpoint="${__github_api__BASE}${__github_api__TAG_REF_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  endpoint="${endpoint//:tag:/$tag}"
  echo "$endpoint"
}

:<<'DOC'
Checks whether a tag ref exists on a GitHub repository.
Returns 0 if the tag exists, 1 otherwise.

Usage: github_tag_exists "$repo_options"
DOC
function github_tag_exists() {
  local options="$1"
  local token endpoint status

  token="$(jget "$options" '.token')"
  endpoint="$(__github_api__tag_ref_endpoint "$options")"

  status=$(curl -s -o /dev/null -w "%{http_code}" \
    -H "Authorization: Bearer $token" \
    "$endpoint")
  [ "$status" = "200" ]
}

:<<'DOC'
Lists all v* tags on a GitHub repository.

Usage: github_list_tags "$repo_options"
DOC
function github_list_tags() {
  local options="$1"
  local owner repo token

  owner="$(jget "$options" '.owner')"
  repo="$(jget "$options" '.repo')"
  token="$(jget "$options" '.token')"

  curl -s -H "Authorization: Bearer $token" \
    "${__github_api__BASE}/repos/${owner}/${repo}/tags?per_page=100" \
    | jq -r '.[].name | select(startswith("v"))'
}

:<<'DOC'
Lists all release tag names on a GitHub repository.

Usage: github_list_release_tags "$repo_options"
DOC
function github_list_release_tags() {
  local options="$1"
  local owner repo token

  owner="$(jget "$options" '.owner')"
  repo="$(jget "$options" '.repo')"
  token="$(jget "$options" '.token')"

  curl -s \
    -H "Authorization: Bearer $token" \
    "${__github_api__BASE}/repos/${owner}/${repo}/releases?per_page=100" \
    | jq -r '.[].tag_name'
}
