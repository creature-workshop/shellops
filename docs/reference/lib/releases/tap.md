# lib/releases/tap.sh (module)

Publishing a tag's Homebrew formula from a pipeline with no ladder: the tag
is held to a confidence gate, rc unless the caller says otherwise, and the
tap is reached as a homebrew-tap target (lib/homebrew/tap.sh) when
it passes. A repository whose ladder lists the tap needs none of this:
releases__release_reach puts the tag there through the same target.

## Public functions

### `releases__release_tap_options`

Default options for releases__release_publish_tap.

  tag        the tag to publish
  gate       the channel at or above which the tap is reached
  tap        the tap repository's clone URL, without credentials
  asset_url  where the formula downloads from; empty means the tag's GitHub release
  artifact   the name the tarballs carry; empty means the manifest's command-name
  outdir     the directory the tarballs sit in

Usage: releases__release_tap_options

### `releases__release_tap_pipeline_options`

Prints the options a tag pipeline gives releases__release_publish_tap: the tag the
manifest records, and the tarballs where the artifacts file $1 sits. The
rest keeps its defaults for the caller to patch. Fails for a version no tag
records.

Usage: releases__release_tap_pipeline_options ./dist/artifacts.json

### `releases__release_publish_tap`

Reaches the tap with the tag's commit when the tag is at or above the gate,
or stable; below it, logs and does nothing. Fails when the tag or the tap is
missing, or the target refuses the commit.

Usage: releases__release_publish_tap "$(releases__release_tap_options)"

## Private functions

- `__releases__tap__target`

