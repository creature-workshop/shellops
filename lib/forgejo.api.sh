#!/usr/bin/env bash

:<<'DOC'
Forgejo API client for releases and pull request metadata.
Depends on manifest.api.sh for default owner/repo values.
DOC

import "$SHELLOPS_DIR/lib/manifest.api.sh"

__forgejo_api__BASE="${FORGEJO_API_BASE:-https://creature-workshop.kernelle-soft.com}"
__forgejo_api__RELEASE_ENDPOINT="/api/v1/repos/:owner:/:repo:/releases"
__forgejo_api__UPLOAD_ENDPOINT="/api/v1/repos/:owner:/:repo:/releases/:release_id:/assets?name=:filename:"
__forgejo_api__PULL_REQUEST_ENDPOINT="/api/v1/repos/:owner:/:repo:/pulls/:pr_number:"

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
    '.token'      ""
}

:<<'DOC'
Creates default upload options populated with owner/repo from manifest.json.

Usage: new_upload_options
DOC
function new_upload_options() {
  jq_set "{}" \
    '.owner'        "$(manifest_get org)" \
    '.repo'         "$(manifest_get repo)" \
    '.release_id'   "" \
    '.filename'     "" \
    '.filepath'     "" \
    '.token'        ""
}

function __forgejo_api__release_endpoint() {
  local options="$1"
  local endpoint owner repo

  owner="$(jq_get "$options" '.owner')"
  if [[ -z "$owner" ]]; then
    error "Cannot format release endpoint. No owner is defined: $(jq_dump "$options" 'del(.token)')"
    return 1
  fi

  repo="$(jq_get "$options" '.repo')"
  if [[ -z "$repo" ]]; then
    error "Cannot format release endpoint. No repo is defined: $(jq_dump "$options" 'del(.token)')"
    return 1
  fi

  endpoint="${__forgejo_api__BASE}${__forgejo_api__RELEASE_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  echo "$endpoint"
}

function __forgejo_api__release_body() {
  local options="$1"
  jq_dump "$options" "{tag_name,name,body,prerelease}"
}

function __forgejo_api__upload_endpoint() {
  local options="$1"
  local endpoint owner repo release_id filename

  owner="$(jq_get "$options" '.owner' "$(manifest_get org)")"
  repo="$(jq_get "$options" '.repo' "$(manifest_get repo)")"
  release_id="$(jq_get "$options" '.release_id')"
  filename="$(jq_get "$options" '.filename')"

  endpoint="${__forgejo_api__BASE}${__forgejo_api__UPLOAD_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  endpoint="${endpoint//:release_id:/$release_id}"
  endpoint="${endpoint//:filename:/$filename}"
  echo "$endpoint"
}

function __forgejo_api__pull_request_endpoint() {
  local options owner repo pr_number endpoint
  options="$1"

  owner="$(jq_get "$options" '.owner' "$(manifest_get org)")"
  repo="$(jq_get "$options" '.repo' "$(manifest_get repo)")"
  pr_number="$(jq_get "$options" '.pr_number')"

  if [[ -z "$pr_number" ]]; then
    error "Cannot create PR endpoint. Pull request number is undefined"
    return 1
  fi

  endpoint="${__forgejo_api__BASE}${__forgejo_api__PULL_REQUEST_ENDPOINT}"
  endpoint="${endpoint//:owner:/$owner}"
  endpoint="${endpoint//:repo:/$repo}"
  endpoint="${endpoint//:pr_number:/$pr_number}"

  echo "$endpoint"
}

:<<'DOC'
Fetches pull request metadata from the Forgejo API.

Usage: get_pull_request '{"pr_number":1, "token":"xxx"}'

  owner and repo fall back to manifest.json if not provided.
DOC
function get_pull_request() {
  local options endpoint token
  options="$1"

  token="$(jq_get "$options" '.token')"
  if [[ -z "$token" ]]; then
    error "No authorization token set"
    return 1
  fi

  endpoint="$(__forgejo_api__pull_request_endpoint "$options")"
  if [[ -z "$endpoint" ]]; then
    error "Cannot create pull request endpoint for options: $(jq_dump "$options" 'del(.token)')"
    return 1
  fi

  local -a base_args=(-s -w '\n%{http_code}' -H "Accept: application/json" -H "Authorization: token $token")

  local retries=3 cooldown=1 timeout_step=2
  local raw http_code result curl_err

  for (( attempt = 1; attempt <= retries; attempt++ )); do
    (( attempt > 1 )) && sleep "$cooldown"

    local timeout=$(( timeout_step * attempt ))
    local max_time=$(( timeout * 4 ))

    curl_err="$(mktemp)"
    raw="$(curl "${base_args[@]}" --connect-timeout "$timeout" --max-time "$max_time" "$endpoint" 2>"$curl_err")" || true
    http_code="$(tail -n1 <<< "$raw")"
    result="$(sed '$d' <<< "$raw")"

    if [[ "$http_code" == "200" ]]; then
      rm -f "$curl_err"
      break
    fi

    if [[ -s "$curl_err" ]]; then
      warn "Attempt $attempt: $(cat "$curl_err")"
    fi
    rm -f "$curl_err"

    [[ "$http_code" != 5* && -n "$http_code" ]] && break
  done

  if [[ "$http_code" != "200" ]]; then
    error "Failed to fetch PR metadata (HTTP $http_code) from $endpoint after $retries attempts"
    return 1
  fi

  echo "$result"
}

:<<'DOC'
Creates a release via the Forgejo API.

Usage: create_release "\$release_options"
DOC
function create_release() {
  local options endpoint token body result
  options="$1"

  token="$(jq_get "$options" '.token')"
  if [[ -z "$token" ]]; then
    error "No authorization token set"
    return 1
  fi

  endpoint="$(__forgejo_api__release_endpoint "$options")"
  if [[ -z "$endpoint" ]]; then
    error "Cannot create release endpoint for options: $(jq_dump "$options" 'del(.token)')"
    return 1
  fi

  body="$(__forgejo_api__release_body "$options")"
  if [[ -z "$body" ]]; then
    error "Cannot create release body for options: $(jq_dump "$options" 'del(.token)')"
    return 1
  fi

  result="$(
    curl -X POST \
      -H "Accept: application/json" \
      -H "Content-Type: application/json" \
      -H "Authorization: token $token" \
      --data "$body" \
      "$endpoint"
  )"

  echo "$result"
}

:<<'DOC'
Uploads a file as a release asset on Forgejo.

Usage: upload_artifact "\$upload_options"
DOC
function upload_artifact() {
  local options endpoint token filepath filename result
  options="$1"

  filepath="$(jq_get "$options" '.filepath')"
  filename="$(jq_get "$options" '.filename')"
  if [[ -z "$filepath"  || -z "$filename" ]]; then
    error "Incomplete file upload information. name: '$filename', path: '$filepath'"
    return 1
  fi

  token="$(jq_get "$options" '.token')"
  if [[ -z "$token" ]]; then
    error "No authorization token set"
    return 1
  fi

  endpoint="$(__forgejo_api__upload_endpoint "$options")"
  if [[ -z "$endpoint" ]]; then
    error "Cannot create upload endpoint for options: $(jq_dump "$options" 'del(.token)')"
    return 1
  fi

  result="$(
    curl -X POST \
      -H "Accept: application/json" \
      -H "Authorization: token $token" \
      -F "attachment=@$filepath" \
      "$endpoint"
  )"

  echo "$result"
}
