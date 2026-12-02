#!/bin/sh

: <<'FRAGMENT'
Publishing a tag's release to a GitHub repository. The tag reaches GitHub
through a push mirror on the mirror's own clock, so the publish waits for it
before creating anything and never pushes the tag itself. The release opens
at the project's confidence gate unless the caller says otherwise: a tag below
the gate gets no GitHub release, a prerelease at or above it gets one flagged
prerelease so "latest" stays on the stable release, and a stable tag gets the
release itself. The files the build wrote go on it with their SHA256SUMS.

Publishing the same tag twice is a no-op: a release the tag already carries
is kept and only the assets it lacks are uploaded, so a run that failed part
way through finishes on the next.
FRAGMENT

: <<'PUB_FUN'
Writes the default options for github__publish_release into the variable
named first, with owner and repo from manifest.json. The options name
GitHub as their forge, so forge__publish_release runs them on this adaptor.

  forge      github
  tag        the tag to publish
  owner      the GitHub repository the mirror pushes to
  repo
  artifacts  the files to upload, a struct array of paths
  outdir     the directory SHA256SUMS is written to, beside the artifacts
  gate       the channel at or above which the release opens; the
             project's confidence gate (versions__confidence_gate)
  body       the release notes; empty names the tag alone
  timeout    seconds to wait for the tag to reach GitHub
  interval   seconds between two looks for it
  token      the GitHub token

Usage: github__publish_release_options options
PUB_FUN
github__publish_release_options() {
  __github__publish_release_options__owner="$(manifest__get org)"
  __github__publish_release_options__repo="$(manifest__get repo)"
  @arr __github__publish_release_options__artifacts
  versions__confidence_gate __github__publish_release_options__gate

  @obj "$1" \
    '.forge'     github \
    '.tag'       "" \
    '.owner'     "$__github__publish_release_options__owner" \
    '.repo'      "$__github__publish_release_options__repo" \
    '.artifacts' "$__github__publish_release_options__artifacts" \
    '.outdir'    "." \
    '.gate'      "$__github__publish_release_options__gate" \
    '.body'      "" \
    '.timeout'   420 \
    '.interval'  15 \
    '.token'     ""
}

: <<'PUB_FUN'
Publishes the release for .tag on .owner/.repo as the module doc says:
nothing below .gate, otherwise a wait for the tag, the release found or
created, and every artifact and the SHA256SUMS not yet on it uploaded.
Fails when the tag is missing, the wait runs out, or GitHub refuses a call.

Usage: github__publish_release "$options"
PUB_FUN
github__publish_release() {
  @get __github__publish_release__tag "$1" '.tag' ''
  if ! @defined "$__github__publish_release__tag"; then
    error "github__publish_release: no tag to publish"
    return 1
  fi

  __github__publish_release__clears_gate __github__publish_release__clears "$1"
  if @is_false "$__github__publish_release__clears"; then
    return 0
  fi

  github__wait_for_tag "$1" || return 1
  __github__publish_release__found_or_created __github__publish_release__release "$1" || return 1
  __github__publish_release__uploaded __github__publish_release__counts "$1" "$__github__publish_release__release" || return 1

  __github__publish_release__report "$__github__publish_release__tag" "$__github__publish_release__counts"
}

: <<'FUN'
Writes true into the variable named first when the tag of <options> is at
or above their gate, and false otherwise. Says so when the tag is below it.
Options that name no gate have the project's confidence gate.
FUN
__github__publish_release__clears_gate() {
  versions__confidence_gate __github__publish_release__clears_gate__default
  @get __github__publish_release__clears_gate__gate "$2" '.gate' "$__github__publish_release__clears_gate__default"
  @get __github__publish_release__clears_gate__tag "$2" '.tag'

  __github__publish_release__opens \
    __github__publish_release__clears_gate__is_open \
    "$__github__publish_release__clears_gate__tag" \
    "$__github__publish_release__clears_gate__gate"

  if @is_false "$__github__publish_release__clears_gate__is_open"; then
    info "$__github__publish_release__clears_gate__tag is below the $__github__publish_release__clears_gate__gate gate: no GitHub release"
  fi

  @copy "$1" "$__github__publish_release__clears_gate__is_open"
}

: <<'FUN'
Uploads the files of <options> that the release <release> lacks, with
their SHA256SUMS, and writes the counts {uploaded, present} into the
variable named first.
FUN
__github__publish_release__uploaded() {
  __github__publish_release__artifacts_with_checksums __github__publish_release__uploaded__artifacts "$2" || return 1

  github__upload_missing_assets "$1" "$2" "$3" "$__github__publish_release__uploaded__artifacts"
}

: <<'FUN'
Reports the release of the tag <tag> as published, with the counts
{uploaded, present} of its files.
FUN
__github__publish_release__report() {
  @get __github__publish_release__report__uploaded "$2" '.uploaded'
  @get __github__publish_release__report__present "$2" '.present'

  info "Published GitHub release $1: $__github__publish_release__report__uploaded uploaded, $__github__publish_release__report__present already there"
}

: <<'FUN'
Writes true into the variable named first when a release for the tag <tag>
opens on GitHub, and false otherwise. A release opens when the tag's channel
is at or above the gate <gate>, or the tag is stable. A leading v is how git
writes the tag and is not part of the version.

  __github__publish_release__opens opens v1.2.0-beta.1 beta  ->  opens=true
  __github__publish_release__opens opens 1.2.0-dev.3 beta    ->  opens=false
FUN
__github__publish_release__opens() {
  @succeeds "$1" versions__version_meets_confidence "${2#v}" "$3"
}

: <<'FUN'
Writes true into the variable named first when the tag <tag> is a
prerelease, and false for a stable tag. A prerelease is flagged on GitHub,
so that "latest" stays on the stable release.

  __github__publish_release__is_prerelease pre v1.2.0-rc.1  ->  pre=true
  __github__publish_release__is_prerelease pre v1.2.0       ->  pre=false
FUN
__github__publish_release__is_prerelease() {
  @fails "$1" versions__is_release_version "${2#v}"
}

: <<'FUN'
Writes the release for the tag of <options> into the variable named first:
the one GitHub already has, or else a new one. Fails when GitHub refuses
either call.
FUN
__github__publish_release__found_or_created() {
  __github__publish_release__found_or_created__existing="$(github__release_for_tag "$2")" || return 1

  if @defined "$__github__publish_release__found_or_created__existing"; then
    __github__publish_release__kept "$1" "$2" "$__github__publish_release__found_or_created__existing"
    return
  fi

  __github__publish_release__created "$1" "$2"
}

: <<'FUN'
Writes the release <release>, which GitHub already has for the tag of
<options>, into the variable named first, and says that it is kept.
FUN
__github__publish_release__kept() {
  @get __github__publish_release__kept__tag "$2" '.tag'
  @get __github__publish_release__kept__id "$3" '.id'

  info "GitHub already carries the release for $__github__publish_release__kept__tag (id $__github__publish_release__kept__id)"
  @copy "$1" "$3"
}

: <<'FUN'
Creates the release for the tag of <options> and writes it into the
variable named first. The release is named after the tag, has the options'
body or the tag's name, and is flagged prerelease below stable. Fails,
showing GitHub's response, when GitHub creates none.
FUN
__github__publish_release__created() {
  @get __github__publish_release__created__tag "$2" '.tag'
  __github__publish_release__create_options __github__publish_release__created__options "$2" || return 1

  __github__publish_release__created__release="$(github_create_release "$__github__publish_release__created__options")" || return 1
  @get __github__publish_release__created__id "$__github__publish_release__created__release" '.id' ''

  if ! @defined "$__github__publish_release__created__id"; then
    __github__publish_release__refused "$__github__publish_release__created__tag" "$__github__publish_release__created__release"
    return 1
  fi

  info "Created GitHub release $__github__publish_release__created__tag (id $__github__publish_release__created__id)"
  @copy "$1" "$__github__publish_release__created__release"
}

: <<'FUN'
Reports that GitHub created no release for the tag <tag>, with its
response <response>.
FUN
__github__publish_release__refused() {
  @dump __github__publish_release__refused__response "$2"

  error "Failed to create the GitHub release for $1. Response:"
  error "$__github__publish_release__refused__response"
}

: <<'FUN'
Writes the github_create_release options for the publish options <options>
into the variable named first.
FUN
__github__publish_release__create_options() {
  @get __github__publish_release__create_options__tag "$2" '.tag'
  @get __github__publish_release__create_options__owner "$2" '.owner'
  @get __github__publish_release__create_options__repo "$2" '.repo'
  @get __github__publish_release__create_options__token "$2" '.token'
  @get __github__publish_release__create_options__body "$2" '.body' ''

  if ! @defined "$__github__publish_release__create_options__body"; then
    __github__publish_release__create_options__body="Release $__github__publish_release__create_options__tag"
  fi

  __github__publish_release__is_prerelease \
    __github__publish_release__create_options__prerelease \
    "$__github__publish_release__create_options__tag"

  __github__publish_release__create_options__defaults="$(github__new_github_release_options \
    "$__github__publish_release__create_options__owner" \
    "$__github__publish_release__create_options__repo"
  )"

  @set "$1" "$__github__publish_release__create_options__defaults" \
    '.tag_name'   "$__github__publish_release__create_options__tag" \
    '.name'       "$__github__publish_release__create_options__tag" \
    '.body'       "$__github__publish_release__create_options__body" \
    '.prerelease' "$__github__publish_release__create_options__prerelease" \
    '.token'      "$__github__publish_release__create_options__token"
}

: <<'FUN'
Writes the artifacts of <options> into the variable named first, with their
SHA256SUMS file appended. The file is written to the options' outdir.
FUN
__github__publish_release__artifacts_with_checksums() {
  @get __github__publish_release__artifacts_with_checksums__outdir "$2" '.outdir' '.'
  @get __github__publish_release__artifacts_with_checksums__artifacts "$2" '.artifacts'

  __github__publish_release__artifacts_with_checksums__all="$(tarball__with_checksums \
    "$__github__publish_release__artifacts_with_checksums__outdir" \
    "$__github__publish_release__artifacts_with_checksums__artifacts"
  )" || return 1

  @copy "$1" "$__github__publish_release__artifacts_with_checksums__all"
}
