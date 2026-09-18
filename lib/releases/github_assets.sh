#!/bin/sh

import "$SHELLOPS_DIR/lib/github/api.sh"

: <<'FRAGMENT'
Uploading a build's files onto a GitHub release: only the ones the release
does not already carry, so a second run uploads nothing and a run that failed
part way through finishes on the next, and a count of both kinds for the
publish to report.
FRAGMENT

# CONST: How many files the last release_github_upload_missing uploaded.
__release_github_assets__UPLOADED=0

# CONST: How many files the last release_github_upload_missing found on the release already.
__release_github_assets__PRESENT=0

: <<'PUB_FUN'
Uploads every file in the struct array $3 that release $2 does not already
carry as an asset of the same name, with the publish options $1, and prints
how many went up and how many were there. Fails on the first upload GitHub
refuses.

  release_github_upload_missing "$options" "$release" '["./dist/a.tar.gz"]'  ->  {"uploaded":1,"present":0}
PUB_FUN
release_github_upload_missing() {
  __release_github_assets__UPLOADED=0
  __release_github_assets__PRESENT=0
  __release_github_upload_missing__present="$(@pluck "$(@get "$2" '.assets' "$(@arr)")" '.name')"

  @foreach __release_github_assets__upload_one \
    "$3" \
    "$1" \
    "$(@get "$2" '.id')" \
    "$__release_github_upload_missing__present" || return 1

  @obj \
    '.uploaded' "$__release_github_assets__UPLOADED" \
    '.present'  "$__release_github_assets__PRESENT"
}

: <<'FUN'
@foreach callback: uploads the wrapped path $1 to release $3 with the
publish options $2, unless the asset names in $4 already hold its name.
FUN
__release_github_assets__upload_one() {
  __release_github_assets__upload_one__path="$(@unwrap "$1")"
  __release_github_assets__upload_one__name="${__release_github_assets__upload_one__path##*/}"
  if @is_true "$(@any __release_github_assets__name_is "$4" "$__release_github_assets__upload_one__name")"; then
    log "$__release_github_assets__upload_one__name is already on the release"
    __release_github_assets__PRESENT=$(( __release_github_assets__PRESENT + 1 ))
    return 0
  fi

  __release_github_assets__upload_one__options="$(@set "$(new_github_upload_options "$(@get "$2" '.owner')" "$(@get "$2" '.repo')")" \
    '.release_id' "$3" \
    '.filename'   "$__release_github_assets__upload_one__name" \
    '.filepath'   "$__release_github_assets__upload_one__path" \
    '.token'      "$(@get "$2" '.token')"
  )"
  log "Uploading $__release_github_assets__upload_one__name to GitHub..."
  github_upload_artifact "$__release_github_assets__upload_one__options" > /dev/null || return 1
  __release_github_assets__UPLOADED=$(( __release_github_assets__UPLOADED + 1 ))
}

: <<'FUN'
@any callback: true when the wrapped asset name $1 is $2.
FUN
__release_github_assets__name_is() {
  [ "$(@unwrap "$1")" = "$2" ]
}
