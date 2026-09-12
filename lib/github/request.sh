#!/bin/sh

:<<'DOC'
How a GitHub request is authorised and shaped: the token check, the headers, and the release body.
DOC

__github_api__validate_token() {
  __github_api__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__github_api__validate_token__token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$__github_api__validate_token__token"
}

__github_api__http_opts() {
  @obj '.auth' "Bearer $1" '.accept' "application/vnd.github+json"
}

__github_api__release_body() {
  @dump "$1" "{tag_name,name,body,prerelease}"
}
