#!/bin/sh

: <<'FRAGMENT'
Uploading a build's files onto a GitHub release: only the ones the release
does not already carry, so a second run uploads nothing and a run that failed
part way through finishes on the next, and a count of both kinds for the
publish to report.
FRAGMENT

# CONST: How many files the last github__upload_missing_assets uploaded.
__github__release_assets__UPLOADED=0

# CONST: How many files the last github__upload_missing_assets found on the release already.
__github__release_assets__PRESENT=0

: <<'PUB_FUN'
Uploads every file of the struct array <paths> that the release <release>
does not already have as an asset of the same name, with the publish
options <options>. Writes how many were uploaded and how many were already
there into the variable named first. Fails on the first upload GitHub
refuses.

  github__upload_missing_assets counts "$options" "$release" '["./dist/a.tar.gz"]'  ->  counts={"uploaded":1,"present":0}

args:
  $1  The name of the variable that receives the counts
  $2  The publish options
  $3  The release, as GitHub describes it
  $4  The paths of the files
PUB_FUN
github__upload_missing_assets() {
  __github__release_assets__UPLOADED=0
  __github__release_assets__PRESENT=0

  @arr __github__upload_missing_assets__no_assets
  @get __github__upload_missing_assets__assets "$3" '.assets' "$__github__upload_missing_assets__no_assets"
  @pluck __github__upload_missing_assets__present "$__github__upload_missing_assets__assets" '.name'
  @get __github__upload_missing_assets__id "$3" '.id'

  @foreach __github__release_assets__upload_one \
    "$4" \
    "$2" \
    "$__github__upload_missing_assets__id" \
    "$__github__upload_missing_assets__present" \
    || return 1

  @obj "$1" \
    '.uploaded' "$__github__release_assets__UPLOADED" \
    '.present'  "$__github__release_assets__PRESENT"
}

: <<'FUN'
@foreach callback: uploads the wrapped path $1 to release $3 with the
publish options $2, unless the asset names in $4 already hold its name.
FUN
__github__release_assets__upload_one() {
  @unwrap __github__release_assets__upload_one__path "$1"
  __github__release_assets__upload_one__name="${__github__release_assets__upload_one__path##*/}"
  if @any __github__release_assets__upload_one__already __github__release_assets__name_is "$4" "$__github__release_assets__upload_one__name"; @is_true "$__github__release_assets__upload_one__already"; then
    info "$__github__release_assets__upload_one__name is already on the release"
    __github__release_assets__PRESENT=$(( __github__release_assets__PRESENT + 1 ))
    return 0
  fi

  @get __github__release_assets__upload_one__owner "$2" '.owner'
  @get __github__release_assets__upload_one__repo "$2" '.repo'
  @get __github__release_assets__upload_one__token "$2" '.token'
  @set __github__release_assets__upload_one__options "$(github__new_github_upload_options "$__github__release_assets__upload_one__owner" "$__github__release_assets__upload_one__repo")" \
    '.release_id' "$3" \
    '.filename'   "$__github__release_assets__upload_one__name" \
    '.filepath'   "$__github__release_assets__upload_one__path" \
    '.token'      "$__github__release_assets__upload_one__token"
  info "Uploading $__github__release_assets__upload_one__name to GitHub..."
  github_upload_artifact "$__github__release_assets__upload_one__options" > /dev/null || return 1
  __github__release_assets__UPLOADED=$(( __github__release_assets__UPLOADED + 1 ))
}

: <<'FUN'
@any callback: true when the wrapped asset name $1 is $2.
FUN
__github__release_assets__name_is() {
  @unwrap __github__release_assets__name_is__text "$1"
  [ "$__github__release_assets__name_is__text" = "$2" ]
}
