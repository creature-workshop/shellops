#!/bin/sh

:<<'FRAGMENT'
Publishing a tag's release on a GitLab project. The project has the tag
already. Publishing the same tag twice is a no-op: a release the tag already
has is kept as it is.
FRAGMENT

# CONST: The REST route of the release of one tag.
__gitlab__RELEASE_ENDPOINT="/api/v4/projects/:project_id:/releases/:tag_name:"

:<<'PUB_FUN'
Publishes the release for .tag on the project the options name, with .body
as its description, unless the tag has a release already. The release is
called .name, or the tag when the options give no name. Fails when the
options name no tag or GitLab refuses a call.

  gitlab__publish_release '{"host": "https://gitlab.com", "owner": "g", "repo": "r", "tag": "1.2.0", "body": "...", "token": "..."}'

Usage: gitlab__publish_release <options>
PUB_FUN
gitlab__publish_release() {
  @get __gitlab__publish_release__tag "$1" '.tag' ''
  if ! @defined "$__gitlab__publish_release__tag"; then
    error "gitlab__publish_release: no tag to publish"
    return 1
  fi

  __gitlab__publish_release__token="$(__gitlab__validate_token "$1")" || return 1
  __gitlab__publish_release__http_opts="$(__gitlab__http_opts "$__gitlab__publish_release__token")"

  __gitlab__publish_release__existing __gitlab__publish_release__found "$1" "$__gitlab__publish_release__http_opts" || return 1
  if @defined "$__gitlab__publish_release__found"; then
    info "GitLab already has the release for $__gitlab__publish_release__tag"
    return 0
  fi

  __gitlab__publish_release__create "$1" "$__gitlab__publish_release__http_opts" || return 1
  info "Created GitLab release $__gitlab__publish_release__tag"
}

:<<'FUN'
Writes the release the project has for the tag of <options> into the
variable named first, and nothing when the tag has none. <http_opts> are
the options of the request.
FUN
__gitlab__publish_release__existing() {
  @get __gitlab__publish_release__existing__tag "$2" '.tag'
  @set __gitlab__publish_release__existing__options "$2" '.tag_name' "$__gitlab__publish_release__existing__tag"
  __gitlab__publish_release__existing__url="$(__gitlab__rest_url "$__gitlab__publish_release__existing__options" "$__gitlab__RELEASE_ENDPOINT")" || return 1

  __gitlab__publish_release__existing__release="$(forge__base__probe "$__gitlab__publish_release__existing__url" "$3")" || return 1
  @copy "$1" "$__gitlab__publish_release__existing__release"
}

:<<'FUN'
Creates the release for the options' tag, with the options' name, or the
tag when they give none, and the options' body as its description.
FUN
__gitlab__publish_release__create() {
  @get __gitlab__publish_release__create__tag "$1" '.tag'
  @get __gitlab__publish_release__create__body "$1" '.body' ''
  @get __gitlab__publish_release__create__name "$1" '.name' "$__gitlab__publish_release__create__tag"
  __gitlab__publish_release__create__url="$(__gitlab__rest_url "$1" "$__gitlab__RELEASES_ENDPOINT")" || return 1

  @obj __gitlab__publish_release__create__release \
    '.tag_name'    "$__gitlab__publish_release__create__tag" \
    '.name'        "$__gitlab__publish_release__create__name" \
    '.description' "$__gitlab__publish_release__create__body"
  @dump __gitlab__publish_release__create__payload "$__gitlab__publish_release__create__release"

  http__post "$__gitlab__publish_release__create__url" "$__gitlab__publish_release__create__payload" "$2" > /dev/null
}
