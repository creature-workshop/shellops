#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/releases/prepare.sh" \
  "$SHELLOPS_DIR/lib/tarball/api.sh"

: <<'MODULE'
What a tag pipeline publishes to a copy of its repository on another forge:
the tag it runs for, the files its build wrote, and a body that links the
release on the forge the pipeline runs on. Nothing here names a forge: the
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
