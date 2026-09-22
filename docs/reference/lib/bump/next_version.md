# lib/bump/next_version.sh (fragment)

The version a merge's labels plan, worked out from the current version alone:
no manifest, no tags, no network. A prerelease plans its next prerelease and a
clean version opens a dev series or cuts a release; the labels pick the level
either way.

This is the planner CI runs on a code review, so the version lands in the diff
the review is judged on.

## Public functions

### `bump__compute_next_version`

Computes the next version from the current version, the PR labels, and the
channel a clean version plans on when the labels name none.

Pure function: no side effects, no API calls.

Usage: bump__compute_next_version "$latest" "$labels" "$channel"

  latest:  current version string (e.g. "1.0.0" or "1.1.0-dev.3")
  labels:  JSON array of PR label names
  channel: dev or stable, what manifest.json's default-channel declares;
           empty or omitted reads as dev

The labels pick the level, and on a clean version the channel picks the
track:

  bump__compute_next_version 0.63.3 '["type/fix"]' dev         ->  0.63.4-dev.1
  bump__compute_next_version 0.63.3 '["type/feature"]' dev     ->  0.64.0-dev.1
  bump__compute_next_version 0.63.3 '["type/fix"]' stable      ->  0.63.4
  bump__compute_next_version 0.63.3 '["meta/release"]' dev     ->  0.63.4

A prerelease plans the same on either channel: the next dev, a promotion up
the ladder, or the clean version from meta/release.

Outputs the next version string.

## Private functions

- `__bump__plan_from_clean`

