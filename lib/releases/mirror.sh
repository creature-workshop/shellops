#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/releases/notes.sh" \
  "$SHELLOPS_DIR/lib/releases/prepare.sh" \
  "$SHELLOPS_DIR/lib/tarball/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
What a tag pipeline publishes to a copy of its repository on another forge:
the tag it runs for, the files its build wrote, and a body: a link to the
release on the forge the pipeline runs on, or the release notes written for
a reader on another forge. Nothing here names a forge: the
caller brings the options of the forge it publishes to, and the forge of the
run says where its own release is.
MODULE

: <<'PUB_FUN'
Writes the publish options that a tag pipeline describes into the variable
named first: the options <defaults> of the forge published to, with the tag
the manifest records, the files that the artifacts file <file> names, and a
body that links the release on the forge of the run. An artifacts file that
does not exist gives the release no assets. Fails when the file names a
missing path or no tag records the version.

Usage: releases__mirror__pipeline_options options "$defaults" ./dist/artifacts.json

args:
  $1  The name of the variable that receives the options
  $2  The default publish options of the forge published to
  $3  The artifacts file, or the empty string
PUB_FUN
releases__mirror__pipeline_options() {
  __releases__mirror__pipeline_options__tag="$(releases__release_recorded_tag)" || return 1
  __releases__mirror__pipeline_options__artifacts="$(tarball__artifacts_from "$3")" || return 1
  __releases__mirror__pipeline_options__outdir="$(tarball__artifacts_dir "$3")"

  if @defined "$3" && [ ! -f "$3" ]; then
    info "no artifacts file at $3: publishing the release without assets"
  fi

  releases__mirror__link_body __releases__mirror__pipeline_options__body "$__releases__mirror__pipeline_options__tag" || return 1

  @patch "$1" "$2" \
    '.tag'       "$__releases__mirror__pipeline_options__tag" \
    '.artifacts' "$__releases__mirror__pipeline_options__artifacts" \
    '.outdir'    "$__releases__mirror__pipeline_options__outdir" \
    '.body'      "$__releases__mirror__pipeline_options__body"
}

: <<'PUB_FUN'
Writes the body of a release on another forge for the tag <tag> into the
variable named first: a link to the release of the tag on the forge of the
run.

  releases__mirror__link_body body v1.0.0
    ->  body="See the full release notes at https://gitlab.example/g/r/-/releases/v1.0.0"   on a GitLab
PUB_FUN
releases__mirror__link_body() {
  __releases__mirror__link_body__repository="$(forge__repository)" || return 1
  @set __releases__mirror__link_body__release "$__releases__mirror__link_body__repository" '.tag' "$2"
  forge__release_url __releases__mirror__link_body__url "$__releases__mirror__link_body__release" || return 1

  @copy "$1" "See the full release notes at $__releases__mirror__link_body__url"
}

: <<'PUB_FUN'
Writes the release notes of the tag <tag> into the variable named first,
with each author as a plain name, so that the notes mention nobody on
another forge. The notes cover the commits since the tag before it. <token>
reads the code reviews off the forge of the run.

  releases__mirror__notes notes 0.68.0 "$FORGE_ADMIN_TOKEN"
    ->  notes="Released on ... ## Development - Fix crash (!42) by dev ..."

args:
  $1  The name of the variable that receives the notes
  $2  The tag
  $3  The token of the forge the code reviews are on
PUB_FUN
releases__mirror__notes() {
  __releases__mirror__start_of __releases__mirror__notes__from "$2"

  __releases__mirror__notes__notes="$(releases__release_notes_between \
    "$__releases__mirror__notes__from" \
    "$2" \
    "$3" \
    __releases__mirror__with_plain_byline
  )" || return 1

  @copy "$1" "$__releases__mirror__notes__notes"
}

: <<'FUN'
Writes where the notes of the tag <tag> start into the variable named
first: the tag before it, or the first commit when no tag is before it.
FUN
__releases__mirror__start_of() {
  __releases__mirror__start_of__tag="$(versions__get_relevant_baseline_tag "$2")"
  if @defined "$__releases__mirror__start_of__tag"; then
    @copy "$1" "$__releases__mirror__start_of__tag"
    return 0
  fi

  __releases__mirror__start_of__commit="$(versions__initial_commit)"
  @copy "$1" "$__releases__mirror__start_of__commit"
}

: <<'FUN'
@map callback: writes the review <review> into the variable named first,
with its author as a plain name for its byline. A review with no author is
written as it is.

  __releases__mirror__with_plain_byline out '{"author":"dev","title":"Fix crash"}'
    ->  out={"author":"dev","title":"Fix crash","byline":"by dev"}
FUN
__releases__mirror__with_plain_byline() {
  @get __releases__mirror__with_plain_byline__author "$2" '.author' ''
  if ! @defined "$__releases__mirror__with_plain_byline__author"; then
    @copy "$1" "$2"
    return 0
  fi

  @set "$1" "$2" '.byline' "by $__releases__mirror__with_plain_byline__author"
}
