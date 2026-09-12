#!/bin/sh

:<<'DOC'
The GitLab endpoints: the API and GraphQL bases, the REST route templates, and the builders that fill a template from an options struct.
DOC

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
