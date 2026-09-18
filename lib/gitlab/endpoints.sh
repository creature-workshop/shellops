#!/bin/sh

:<<'FRAGMENT'
The GitLab endpoints: the API and GraphQL bases, the REST route templates, and the builders that fill a template from an options struct.
FRAGMENT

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
__gitlab_api__COMMIT_STATUSES_ENDPOINT="/api/v4/projects/:project_id:/statuses/:sha:"
__gitlab_api__JOB_ARTIFACTS_ENDPOINT="/api/v4/projects/:project_id:/jobs/:job_id:/artifacts"
__gitlab_api__BRANCH_ENDPOINT="/api/v4/projects/:project_id:/repository/branches/:branch:"
__gitlab_api__PIPELINES_ENDPOINT="/api/v4/projects/:project_id:/pipelines"
__gitlab_api__USER_ENDPOINT="/api/v4/user"
__gitlab_api__PIPELINE_CANCEL_ENDPOINT="/api/v4/projects/:project_id:/pipelines/:pipeline_id:/cancel"

:<<'DOC'
The instance a request goes to: the .host the options name, or this run's own
GitLab when they name none.

  __gitlab_api__instance '{"host":"https://gitlab.com"}'  ->  https://gitlab.com
DOC
__gitlab_api__instance() {
  __gitlab_api__instance__base="$(@get "$1" '.host' '')"
  if ! @defined "$__gitlab_api__instance__base"; then
    __gitlab_api__instance__base="$__gitlab_api__BASE"
  fi

  printf '%s\n' "$__gitlab_api__instance__base"
}

:<<'DOC'
REST URL builder. Substitutes :placeholder: tokens against the values
read out of $options, under the instance the options' .host names, or this
run's own GitLab when they name none.

  __gitlab_api__rest_url '{"owner":"a","repo":"b","host":"https://gitlab.com"}' "$__gitlab_api__LABELS_ENDPOINT"
    ->  https://gitlab.com/api/v4/projects/a%2Fb/labels
DOC
__gitlab_api__rest_url() {
  __gitlab_api__rest_url__project_id="$(__gitlab_api__project_id "$1")" || return 1
  __gitlab_api__rest_url__base="$(__gitlab_api__instance "$1")"

  __gitlab_api__rest_url__url="${__gitlab_api__rest_url__base}${2}"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":project_id:" "$__gitlab_api__rest_url__project_id")"

  @let "$1" __gitlab_api__rest_url__ tag_name release_id label_id filepath_encoded sha job_id branch_encoded pipeline_id

  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":tag_name:" "$__gitlab_api__rest_url__tag_name")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":release_id:" "$__gitlab_api__rest_url__release_id")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":label_id:" "$__gitlab_api__rest_url__label_id")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":filepath:" "$__gitlab_api__rest_url__filepath_encoded")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":sha:" "$__gitlab_api__rest_url__sha")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":job_id:" "$__gitlab_api__rest_url__job_id")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":branch:" "$__gitlab_api__rest_url__branch_encoded")"
  __gitlab_api__rest_url__url="$(string_replace "$__gitlab_api__rest_url__url" ":pipeline_id:" "$__gitlab_api__rest_url__pipeline_id")"

  echo "$__gitlab_api__rest_url__url"
  @unlet __gitlab_api__rest_url__ tag_name release_id label_id filepath_encoded sha job_id branch_encoded pipeline_id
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
