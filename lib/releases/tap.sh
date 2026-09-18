#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/releases/prepare.sh" \
  "$SHELLOPS_DIR/lib/tarball/api.sh" \
  "$SHELLOPS_DIR/lib/targets/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
Publishing a tag's Homebrew formula from a pipeline with no ladder: the tag
is held to a confidence gate, rc unless the caller says otherwise, and the
tap is reached as a homebrew-tap target (lib/homebrew/tap.sh) when
it passes. A repository whose ladder lists the tap needs none of this:
release_reach puts the tag there through the same target.
MODULE

: <<'PUB_FUN'
Default options for release_publish_tap.

  tag        the tag to publish
  gate       the channel at or above which the tap is reached
  tap        the tap repository's clone URL, without credentials
  asset_url  where the formula downloads from; empty means the tag's GitHub release
  artifact   the name the tarballs carry; empty means the manifest's command-name
  outdir     the directory the tarballs sit in

Usage: release_tap_options
PUB_FUN
release_tap_options() {
  @obj \
    '.tag'       "" \
    '.gate'      "rc" \
    '.tap'       "" \
    '.asset_url' "" \
    '.artifact'  "" \
    '.outdir'    "./dist"
}

: <<'PUB_FUN'
Prints the options a tag pipeline gives release_publish_tap: the tag the
manifest records, and the tarballs where the artifacts file $1 sits. The
rest keeps its defaults for the caller to patch. Fails for a version no tag
records.

Usage: release_tap_pipeline_options ./dist/artifacts.json
PUB_FUN
release_tap_pipeline_options() {
  __release_tap_pipeline_options__tag="$(release_recorded_tag)" || return 1

  @patch "$(release_tap_options)" \
    '.tag'    "$__release_tap_pipeline_options__tag" \
    '.outdir' "$(tarball_artifacts_dir "$1")"
}

: <<'PUB_FUN'
Reaches the tap with the tag's commit when the tag is at or above the gate,
or stable; below it, logs and does nothing. Fails when the tag or the tap is
missing, or the target refuses the commit.

Usage: release_publish_tap "$(release_tap_options)"
PUB_FUN
release_publish_tap() {
  __release_publish_tap__tag="$(@get "$1" '.tag' '')"
  __release_publish_tap__gate="$(@get "$1" '.gate' 'rc')"
  __release_publish_tap__tap="$(@get "$1" '.tap' '')"
  if ! @defined "$__release_publish_tap__tag"; then
    error "release_publish_tap: no tag to publish"
    return 1
  fi
  if ! @defined "$__release_publish_tap__tap"; then
    error "release_publish_tap: no tap to publish $__release_publish_tap__tag to"
    return 1
  fi
  if ! version_meets_confidence "${__release_publish_tap__tag#v}" "$__release_publish_tap__gate"; then
    log "$__release_publish_tap__tag is below the $__release_publish_tap__gate gate: the tap is not reached"
    return 0
  fi

  __release_publish_tap__commit="$(git rev-parse --verify --quiet "${__release_publish_tap__tag}^{commit}")"
  targets_reach "$(__release_tap__target "$1")" "$__release_publish_tap__commit"
}

: <<'FUN'
Prints the homebrew-tap target the options $1 describe: the tap, plus the
download base, artifact name and outdir where the caller set them.

  __release_tap__target '{"tap":"https://g/t.git","asset_url":"","artifact":"","outdir":"./dist"}'
    ->  {"kind":"homebrew-tap","tap":"https://g/t.git","outdir":"./dist"}
FUN
__release_tap__target() {
  @let "$1" __release_tap__target__ tap asset_url artifact outdir

  @patch "$(@obj '.kind' homebrew-tap '.tap' "$__release_tap__target__tap")" \
    '.asset_url' "$__release_tap__target__asset_url" \
    '.artifact'  "$__release_tap__target__artifact" \
    '.outdir'    "$__release_tap__target__outdir"
  __release_tap__target__status=$?
  @unlet __release_tap__target__ tap asset_url artifact outdir
  return "$__release_tap__target__status"
}
