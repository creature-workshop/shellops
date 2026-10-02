#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/releases/prepare.sh" \
  "$SHELLOPS_DIR/lib/tarball/api.sh" \
  "$SHELLOPS_DIR/lib/targets/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
Publishing a tag's Homebrew formula from a pipeline with no ladder: the tag
is held to a confidence gate, stable unless the caller says otherwise, and
the tap is reached as a homebrew-tap target (lib/homebrew/tap.sh) when it
passes. Homebrew orders versions by rules of its own, which read a counter
tag as newer than its clean version, so the tap receives stable releases
alone (ADR.17@global). A repository whose ladder lists the tap needs none of
this: releases__release_reach puts the tag there through the same target.
MODULE

: <<'PUB_FUN'
Default options for releases__release_publish_tap.

  tag        the tag to publish
  gate       the channel at or above which the tap is reached, stable
  tap        the tap repository's clone URL, without credentials
  asset_url  where the formula downloads from; empty means the tag's GitHub release
  artifact   the name the tarballs carry; empty means the manifest's command-name
  outdir     the directory the tarballs sit in

Usage: releases__release_tap_options
PUB_FUN
releases__release_tap_options() {
  @obj \
    '.tag'       "" \
    '.gate'      "stable" \
    '.tap'       "" \
    '.asset_url' "" \
    '.artifact'  "" \
    '.outdir'    "./dist"
}

: <<'PUB_FUN'
Prints the options a tag pipeline gives releases__release_publish_tap: the tag the
pipeline releases (releases__release_recorded_tag), and the tarballs where the
artifacts file $1 sits. The rest keeps its defaults for the caller to patch.
Fails when no tag is there to release.

Usage: releases__release_tap_pipeline_options ./dist/artifacts.json
PUB_FUN
releases__release_tap_pipeline_options() {
  __releases__release_tap_pipeline_options__tag="$(releases__release_recorded_tag)" || return 1

  @patch "$(releases__release_tap_options)" \
    '.tag'    "$__releases__release_tap_pipeline_options__tag" \
    '.outdir' "$(tarball__artifacts_dir "$1")"
}

: <<'PUB_FUN'
Reaches the tap with the tag's commit when the tag is at or above the gate,
or stable; below it, logs and does nothing. Fails when the tag or the tap is
missing, or the target refuses the commit.

Usage: releases__release_publish_tap "$(releases__release_tap_options)"
PUB_FUN
releases__release_publish_tap() {
  __releases__release_publish_tap__tag="$(@get "$1" '.tag' '')"
  __releases__release_publish_tap__gate="$(@get "$1" '.gate' 'rc')"
  __releases__release_publish_tap__tap="$(@get "$1" '.tap' '')"
  if ! @defined "$__releases__release_publish_tap__tag"; then
    error "releases__release_publish_tap: no tag to publish"
    return 1
  fi
  if ! @defined "$__releases__release_publish_tap__tap"; then
    error "releases__release_publish_tap: no tap to publish $__releases__release_publish_tap__tag to"
    return 1
  fi
  if ! versions__version_meets_confidence "${__releases__release_publish_tap__tag#v}" "$__releases__release_publish_tap__gate"; then
    log "$__releases__release_publish_tap__tag is below the $__releases__release_publish_tap__gate gate: the tap is not reached"
    return 0
  fi

  __releases__release_publish_tap__commit="$(git rev-parse --verify --quiet "${__releases__release_publish_tap__tag}^{commit}")"
  targets__reach "$(__releases__tap__target "$1")" "$__releases__release_publish_tap__commit"
}

: <<'FUN'
Prints the homebrew-tap target the options $1 describe: the tap, plus the
download base, artifact name and outdir where the caller set them.

  __releases__tap__target '{"tap":"https://g/t.git","asset_url":"","artifact":"","outdir":"./dist"}'
    ->  {"kind":"homebrew-tap","tap":"https://g/t.git","outdir":"./dist"}
FUN
__releases__tap__target() {
  @let "$1" __releases__tap__target__ tap asset_url artifact outdir

  @patch "$(@obj '.kind' homebrew-tap '.tap' "$__releases__tap__target__tap")" \
    '.asset_url' "$__releases__tap__target__asset_url" \
    '.artifact'  "$__releases__tap__target__artifact" \
    '.outdir'    "$__releases__tap__target__outdir"
  __releases__tap__target__status=$?
  @unlet __releases__tap__target__ tap asset_url artifact outdir
  return "$__releases__tap__target__status"
}
