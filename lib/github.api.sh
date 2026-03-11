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
