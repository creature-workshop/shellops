# lib/versions/api.sh (module)

API for working with semver versions and git tags.

POSIX sh-clean (no local/[[ ]]/(( ))/arrays): the file may be sourced into the
POSIX-targeted interpreter/emit path. Structured data (parsed versions, the
prerelease-precedence ladder) is expressed through the structs API rather than
bash associative arrays, so the backend stays swappable.

## Public functions

### `parse_version`

Parses a semver string into a version struct on stdout.

Read fields with @get:

  ver="$(parse_version "1.2.3-alpha.4")"
  @get "$ver" '.major'      # 1
  @get "$ver" '.minor'      # 2
  @get "$ver" '.patch'      # 3
  @get "$ver" '.pre_type'   # alpha
  @get "$ver" '.pre_inc'    # 4

Warns and returns non-zero when the input is not valid project semver.

### `is_valid_semver`

Checks whether the provided string is valid project semver.

This is the canonical project semver pattern. An optional leading 'v' (git tag
form) is accepted, plus an optional prerelease channel and increment.

### `version_assert`

Checks that VERSION is one this module can compare, and reports it when it is
not: the error names the offending string, and CONSEQUENCE, when given, says
what the caller will not do about it.

Returns 1 rather than exiting, so the caller decides what a bad version costs.

  version_assert "3.1.0" "refusing to cut it."   # -> 0, silent
  version_assert "nightly" "refusing to cut it."
  # -> 1, and on stderr:
  #    'nightly' is not a version this project can compare; refusing to cut it.

### `bare_version`

Prints the version a tag name carries, whichever form the tag takes: the
repository may write its tags bare or v-prefixed, and the version is the same
either way.

  bare_version "v3.1.0"  ->  3.1.0
  bare_version "3.1.0"   ->  3.1.0

### `is_release_version`

Checks whether or not the semver version passed is a release version

Example:
- 1.0.0 -> true
- 0.4.2 -> true
- 12.20.0-alpha.1 -> false
- 1.0.0-rc.20 -> false

### `get_release_type`

Gets the type of release this version represents

Example:
- 1.0.0 -> major
- 1.4.0 -> minor
- 1.4.2 -> patch
- 1.4.3-dev.1 -> dev
- 1.4.3-alpha.1 -> alpha
- etc

### `version_meets_confidence`

Returns 0 if the version's prerelease channel is at or above the given
threshold, or if the version is a stable release. Returns 1 otherwise.

Channels ordered: dev(0) < alpha(1) < beta(2) < rc(3) < stable.

Usage:
  version_meets_confidence "1.0.0-beta.1" "beta"   # -> 0 (true)
  version_meets_confidence "1.0.0-alpha.2" "beta"   # -> 1 (false)
  version_meets_confidence "1.0.0" "beta"            # -> 0 (true, stable)

### `compare_versions`

  Compares two semver strings. This also accounts for prerelease precedence and increments:
    - dev.1 < dev.2
    - dev.2 < alpha.2 < beta.2 < rc.1

  Returns: -1 if left > right, 1 if left < right, 0 if equal.

### `version_is_newer`

Prints true when LEFT is a newer version than RIGHT, false when it is the same
version or an older one. Prerelease precedence counts, as it does for
compare_versions.

  version_is_newer "3.0.0-dev.34" "3.0.0-dev.33"  ->  true
  version_is_newer "3.0.0-dev.33" "3.0.0-dev.34"  ->  false
  version_is_newer "3.0.0" "3.0.0"                ->  false

### `latest_version`

  Gets the latest tagged version from git. This can be either a pre-release or full release.

  If there is no previous tag, this returns "0.0.0". Otherwise, it will get the current tag
  with the leading 'v' stripped.

### `tag_for_version`

  Prints the name of the tag that records VERSION, in whichever form the
  repository wrote it: the bare version first, then the v-prefixed one, so a
  repository that has moved from one form to the other resolves either way.
  Empty when neither exists, and empty for anything that is not a version:
  a tag naming a tool or a nightly is not a release, whatever it is called.

  Usage: tag_for_version "0.8.0"  # -> "v0.8.0" where the repository tags with the prefix

### `tag_exists`

  Prints true when a tag spelled exactly NAME is in the repository, false
  otherwise. The name is asked about as written, so a caller that cares which
  spelling is taken gets that answer rather than tag_for_version's, which
  reports whichever spelling records a version.

  A tag no branch reaches is invisible to latest_version, which reads the
  newest release with git describe, so a name already taken has to be asked
  about in its own right.

  Usage: tag_exists "v0.8.0"  # -> true

### `latest_tag_date`

  ISO-8601 timestamp of the latest tag (the one latest_version resolves to),
  whether the repository wrote it bare or v-prefixed.

  Echoes empty, and says so on stderr, when no tag records that version, which
  is the case with no tags at all (latest_version is then "0.0.0"), so a caller
  bounding a "since the last release" window knows the window is open.

  Usage: latest_tag_date  # -> "2026-06-17T12:40:00+00:00"

### `latest_release_version`

  Gets the latest release version tag from git (no pre-release suffix), bare or
  v-prefixed. Matches 1.0.0 and v0.5.0 but not v1.0.0-alpha or 1.0.0-rc1.
  Returns the version without the 'v' prefix, or empty string if no release tags exist.

### `latest_prerelease_version`

  Gets the latest pre-release version tag from git (has a - suffix), bare or
  v-prefixed. Matches 1.0.0-alpha, v1.0.0-rc1, 0.5.0-beta.1.
  Returns the version without the 'v' prefix, or empty string if no pre-release tags exist.

### `latest_zero_version`

  Gets the latest 0.x.x release version tag from git (genesis/unfinished), bare
  or v-prefixed. Matches 0.0.1 and v0.5.0 but not 0.1.0-alpha.
  Returns the version without the 'v' prefix, or empty string if no 0.x.x release tags exist.

### `list_commits`

Returns a JSON array of commit objects between two tags.
Each object contains {hash, message, review_number}.

Usage: list_commits "v0.0.1-dev.1" "v0.0.1-dev.2"

### `previous_tag`

Finds the tag immediately before the given tag in git history.

Usage: previous_tag "v0.0.1-dev.3"  # -> "v0.0.1-dev.2"

### `previous_channel_tag`

Finds the most recent tag in the same release channel as the given tag.

Channels group tags by their release type:
  - Prerelease (dev/alpha/beta/rc): same major.minor.patch and pre_type
  - Patch: same major.minor, release tags only
  - Minor: same major, release tags with patch == 0
  - Major: release tags with minor == 0 and patch == 0

Returns empty string when no previous channel tag exists.

Usage: previous_channel_tag "v2.0.3"         # -> "v2.0.2"
       previous_channel_tag "v3.0.1-dev.2"   # -> "v3.0.1-dev.1"
       previous_channel_tag "v2.1.0"         # -> "v2.0.0"

### `get_relevant_baseline_tag`

Tag to diff against when generating release notes.

For a stable release (no prerelease suffix), delegates to previous_channel_tag.

For prerelease tags (dev/alpha/beta/rc), first returns the newest semver-older
tag in the same major.minor.patch target release, regardless of prerelease type.
This lets rc look back to beta/alpha, and later dev tags look back to earlier
dev tags.

When there is no older tag in the same target release (for example dev.1), it
falls back to the previous stable release in the channel that final release
would use (patch/minor/major).

Returns empty when no earlier release anchor exists.

Usage: get_relevant_baseline_tag "v3.6.7-dev.9"  # -> v3.6.7-dev.8
       get_relevant_baseline_tag "v3.6.7-dev.1"  # -> v3.6.6
       get_relevant_baseline_tag "v4.0.0"        # -> v3.0.0

### `initial_commit`

Returns the hash of the repository's initial commit.

Usage: initial_commit  # -> "abc123..."

## Private functions

`__versions_api__precedence`, `__versions_api__compare_components`, `__versions_api__compare_prerelease_type`, `__versions_api__compare_prerelease`, `__versions_api__versions_desc`, `__versions_api__extract_review_number`, `__versions_api__is_same_channel`, `__versions_api__same_field`, `__versions_api__is_final_release`, `__versions_api__same_prerelease_channel`, `__versions_api__same_patch_channel`, `__versions_api__same_minor_channel`, `__versions_api__same_major_channel`, `__versions_api__same_target_release`, `__versions_api__is_same_target_release`

## Constants and variables

### `versions__LEVEL` (public constant)

The level a version bump or a release is: which of the three numbers moves.
Public: get_release_type answers one, and bump ranks and infers them.

