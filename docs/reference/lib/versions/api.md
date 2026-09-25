# lib/versions/api.sh (module)

API for working with semver versions and git tags.

POSIX sh-clean (no local/[[ ]]/(( ))/arrays): the file may be sourced into the
POSIX-targeted interpreter/emit path. Structured data (parsed versions, the
prerelease-precedence ladder) is expressed through the structs API rather than
bash associative arrays, so the backend stays swappable.

## Public functions

### `versions__parse_version`

Parses a semver string into a version struct on stdout.

Read fields with @get:

  ver="$(versions__parse_version "1.2.3-alpha.4")"
  @get "$ver" '.major'      # 1
  @get "$ver" '.minor'      # 2
  @get "$ver" '.patch'      # 3
  @get "$ver" '.pre_type'   # alpha
  @get "$ver" '.pre_inc'    # 4

Warns and returns non-zero when the input is not valid project semver.

### `versions__is_valid_semver`

Checks whether the provided string is valid project semver.

This is the canonical project semver pattern. An optional leading 'v' (git tag
form) is accepted, plus an optional prerelease channel and increment.

### `versions__version_assert`

Checks that VERSION is one this module can compare, and reports it when it is
not: the error names the offending string, and CONSEQUENCE, when given, says
what the caller will not do about it.

Returns 1 rather than exiting, so the caller decides what a bad version costs.

  versions__version_assert "3.1.0" "refusing to cut it."   # -> 0, silent
  versions__version_assert "nightly" "refusing to cut it."
  # -> 1, and on stderr:
  #    'nightly' is not a version this project can compare; refusing to cut it.

### `versions__bare_version`

Prints the version a tag name carries, whichever form the tag takes: the
repository may write its tags bare or v-prefixed, and the version is the same
either way.

  versions__bare_version "v3.1.0"  ->  3.1.0
  versions__bare_version "3.1.0"   ->  3.1.0

### `versions__is_release_version`

Checks whether or not the semver version passed is a release version

Example:
- 1.0.0 -> true
- 0.4.2 -> true
- 12.20.0-alpha.1 -> false
- 1.0.0-rc.20 -> false

### `versions__get_release_type`

Gets the type of release this version represents

Example:
- 1.0.0 -> major
- 1.4.0 -> minor
- 1.4.2 -> patch
- 1.4.3-dev.1 -> dev
- 1.4.3-alpha.1 -> alpha
- etc

### `versions__version_meets_confidence`

Returns 0 if the version's prerelease channel is at or above the given
threshold, or if the version is a stable release. Returns 1 otherwise.

Channels ordered: dev(0) < alpha(1) < beta(2) < rc(3) < stable.

Usage:
  versions__version_meets_confidence "1.0.0-beta.1" "beta"   # -> 0 (true)
  versions__version_meets_confidence "1.0.0-alpha.2" "beta"   # -> 1 (false)
  versions__version_meets_confidence "1.0.0" "beta"            # -> 0 (true, stable)

### `versions__compare_versions`

  Compares two semver strings. This also accounts for prerelease precedence and increments:
    - dev.1 < dev.2
    - dev.2 < alpha.2 < beta.2 < rc.1

  Returns: -1 if left > right, 1 if left < right, 0 if equal.

### `versions__version_is_newer`

Prints true when LEFT is a newer version than RIGHT, false when it is the same
version or an older one. Prerelease precedence counts, as it does for
versions__compare_versions.

  versions__version_is_newer "3.0.0-dev.34" "3.0.0-dev.33"  ->  true
  versions__version_is_newer "3.0.0-dev.33" "3.0.0-dev.34"  ->  false
  versions__version_is_newer "3.0.0" "3.0.0"                ->  false

### `versions__latest_version`

Prints the newest version any tag in the repository records, prerelease or
release, whichever form the tag takes; 0.0.0 when no tag records a version.

Every tag counts, wherever its commit sits. A release above dev is recorded
on a commit off the trunk (ADR 000044), so a reader that walked the trunk's
ancestry would never see it and would plan the next dev of a version that
already shipped stable. Two tags of one version rank as
versions__compare_versions ranks them: by the three numbers, then the tier's
place among the tiers, then the increment, so an alpha outranks every dev of
its version and the clean version outranks them all.

  versions__latest_version  ->  1.2.0-rc.1   (tags 1.2.0-dev.9 on the trunk, 1.2.0-rc.1 on a record)

### `versions__tag_for_version`

  Prints the name of the tag that records VERSION, in whichever form the
  repository wrote it: the bare version first, then the v-prefixed one, so a
  repository that has moved from one form to the other resolves either way.
  Empty when neither exists, and empty for anything that is not a version:
  a tag naming a tool or a nightly is not a release, whatever it is called.

  Usage: versions__tag_for_version "0.8.0"  # -> "v0.8.0" where the repository tags with the prefix

### `versions__tag_exists`

  Prints true when a tag spelled exactly NAME is in the repository, false
  otherwise. The name is asked about as written, so a caller that cares which
  spelling is taken gets that answer rather than versions__tag_for_version's, which
  reports whichever spelling records a version.

  Usage: versions__tag_exists "v0.8.0"  # -> true

### `versions__tag_at`

Prints the first version tag on the commit <ref> names, in whichever form the
repository wrote it, or nothing when that commit carries none. Asks the tags
on the commit itself, not the newest in the repository: a release recorded
off the trunk is newer and is not what <ref> is tagged with. Non-zero when
<ref> resolves to no commit.

  versions__tag_at HEAD  ->  1.2.0-dev.9

Usage: versions__tag_at <ref>

### `versions__nearest_tag`

Prints the nearest version tag HEAD reaches, in whichever form the repository
wrote it, or nothing when HEAD reaches none.

This walks ancestry on purpose. On the trunk the tags reachable are the dev
tags on its landings, and a release above dev sits on a record off the trunk
(ADR 000044); so from the trunk this is the last release cut from it, which is
what bounds a "since the last release" window. For the newest version the
repository holds, ask versions__latest_version.

  versions__nearest_tag  ->  1.2.0-dev.9   (HEAD on the trunk, 1.2.0-rc.1 on a record off it)

### `versions__nearest_tag_date`

ISO-8601 timestamp of the nearest version tag HEAD reaches, whether the
repository wrote it bare or v-prefixed.

Echoes empty, and says so on stderr, when HEAD reaches no version tag, which
is the case with no tags at all, so a caller bounding a "since the last
release" window knows the window is open.

  versions__nearest_tag_date  ->  2026-06-17T12:40:00+00:00

### `versions__latest_release_version`

  Gets the latest release version tag from git (no pre-release suffix), bare or
  v-prefixed. Matches 1.0.0 and v0.5.0 but not v1.0.0-alpha or 1.0.0-rc1.
  Returns the version without the 'v' prefix, or empty string if no release tags exist.

### `versions__latest_prerelease_version`

  Gets the latest pre-release version tag from git (has a - suffix), bare or
  v-prefixed. Matches 1.0.0-alpha, v1.0.0-rc1, 0.5.0-beta.1.
  Returns the version without the 'v' prefix, or empty string if no pre-release tags exist.

### `versions__latest_zero_version`

  Gets the latest 0.x.x release version tag from git (genesis/unfinished), bare
  or v-prefixed. Matches 0.0.1 and v0.5.0 but not 0.1.0-alpha.
  Returns the version without the 'v' prefix, or empty string if no 0.x.x release tags exist.

### `versions__list_commits`

Returns a JSON array of commit objects between two tags.
Each object contains {hash, message, review_number}.

Usage: versions__list_commits "v0.0.1-dev.1" "v0.0.1-dev.2"

### `versions__previous_channel_tag`

Finds the most recent tag in the same release channel as the given tag.

Channels group tags by their release type:
  - Prerelease (dev/alpha/beta/rc): same major.minor.patch and pre_type
  - Patch: same major.minor, release tags only
  - Minor: same major, release tags with patch == 0
  - Major: release tags with minor == 0 and patch == 0

Returns empty string when no previous channel tag exists.

Usage: versions__previous_channel_tag "v2.0.3"         # -> "v2.0.2"
       versions__previous_channel_tag "v3.0.1-dev.2"   # -> "v3.0.1-dev.1"
       versions__previous_channel_tag "v2.1.0"         # -> "v2.0.0"

### `versions__get_relevant_baseline_tag`

Tag to diff against when generating release notes.

For a stable release (no prerelease suffix), delegates to versions__previous_channel_tag.

For prerelease tags (dev/alpha/beta/rc), first returns the newest semver-older
tag in the same major.minor.patch target release, regardless of prerelease type.
This lets rc look back to beta/alpha, and later dev tags look back to earlier
dev tags.

When there is no older tag in the same target release (for example dev.1), it
falls back to the previous stable release in the channel that final release
would use (patch/minor/major).

Returns empty when no earlier release anchor exists.

Usage: versions__get_relevant_baseline_tag "v3.6.7-dev.9"  # -> v3.6.7-dev.8
       versions__get_relevant_baseline_tag "v3.6.7-dev.1"  # -> v3.6.6
       versions__get_relevant_baseline_tag "v4.0.0"        # -> v3.0.0

### `versions__initial_commit`

Returns the hash of the repository's initial commit.

Usage: versions__initial_commit  # -> "abc123..."

## Private functions

- `__versions__precedence`
- `__versions__compare_components`
- `__versions__compare_prerelease_type`
- `__versions__compare_prerelease`
- `__versions__newest_tag`
- `__versions__newest_tag__suffix`
- `__versions__first_version`
- `__versions__tag_at__is_version`
- `__versions__versions_desc`
- `__versions__extract_review_number`
- `__versions__is_same_channel`
- `__versions__same_field`
- `__versions__is_final_release`
- `__versions__same_prerelease_channel`
- `__versions__same_patch_channel`
- `__versions__same_minor_channel`
- `__versions__same_major_channel`
- `__versions__same_target_release`
- `__versions__is_same_target_release`

## Constants and variables

### `versions__LEVEL` (public constant)

The level a version bump or a release is: which of the three numbers moves.
Public: versions__get_release_type answers one, and bump ranks and infers them.

### `versions__TIER` (public constant)

The tiers a prerelease is certified to, from the least confident up, each
member's word being the one its tags carry. A version on a later tier
outranks one on an earlier, whatever the increments, and a clean version
outranks them all; every ranking in this module reads the order here.
Public: the tag words and their order are this module's to declare, and a
reader of tags takes them from here.

