#!/bin/sh

: <<'MODULE'
API for working with semver versions and git tags.

POSIX sh-clean (no local/[[ ]]/(( ))/arrays): the file may be sourced into the
POSIX-targeted interpreter/emit path. Structured data (parsed versions, the
prerelease-precedence ladder) is expressed through the structs API rather than
bash associative arrays, so the backend stays swappable.
MODULE

import \
  "$SHELLOPS_DIR/lib/git/api.sh"

: <<'PUB_CONST'
The level a version bump or a release is: which of the three numbers moves.
Public: versions__get_release_type answers one, and bump ranks and infers them.
PUB_CONST
@enum versions__LEVEL PATCH MINOR MAJOR

: <<'PUB_FUN'
Parses a semver string into a version struct on stdout.

Read fields with @get:

  ver="$(versions__parse_version "1.2.3-alpha.4")"
  @get "$ver" '.major'      # 1
  @get "$ver" '.minor'      # 2
  @get "$ver" '.patch'      # 3
  @get "$ver" '.pre_type'   # alpha
  @get "$ver" '.pre_inc'    # 4

Warns and returns non-zero when the input is not valid project semver.
PUB_FUN
versions__parse_version() {
  if ! versions__is_valid_semver "$1"; then
    warn "'$1' is not a valid semver version for this project"
    return 1
  fi

  __versions__parse_version__rest="$1"
  __versions__parse_version__major="${__versions__parse_version__rest%%.*}"
  __versions__parse_version__rest="${__versions__parse_version__rest#*.}"
  __versions__parse_version__minor="${__versions__parse_version__rest%%.*}"
  __versions__parse_version__rest="${__versions__parse_version__rest#*.}"
  __versions__parse_version__patch="${__versions__parse_version__rest%%-*}"

  __versions__parse_version__pre_type=""
  __versions__parse_version__pre_inc=""
  case "$__versions__parse_version__rest" in
    *-*)
      __versions__parse_version__pre="${__versions__parse_version__rest#*-}"
      __versions__parse_version__pre_type="${__versions__parse_version__pre%%.*}"
      __versions__parse_version__pre_inc="${__versions__parse_version__pre##*.}"
      ;;
  esac

  @obj \
    '.major' "$__versions__parse_version__major" \
    '.minor' "$__versions__parse_version__minor" \
    '.patch' "$__versions__parse_version__patch" \
    '.pre_type' "$__versions__parse_version__pre_type" \
    '.pre_inc' "$__versions__parse_version__pre_inc"
}

: <<'PUB_FUN'
Checks whether the provided string is valid project semver.

This is the canonical project semver pattern. An optional leading 'v' (git tag
form) is accepted, plus an optional prerelease channel and increment.
PUB_FUN
versions__is_valid_semver() {
  printf '%s' "$1" \
    | grep -Eq '^v?[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z]+(\.[0-9]+)?)?$'
}

: <<'PUB_FUN'
Checks that VERSION is one this module can compare, and reports it when it is
not: the error names the offending string, and CONSEQUENCE, when given, says
what the caller will not do about it.

Returns 1 rather than exiting, so the caller decides what a bad version costs.

  versions__version_assert "3.1.0" "refusing to cut it."   # -> 0, silent
  versions__version_assert "nightly" "refusing to cut it."
  # -> 1, and on stderr:
  #    'nightly' is not a version this project can compare; refusing to cut it.
PUB_FUN
versions__version_assert() {
  if versions__is_valid_semver "$1"; then
    return 0
  fi

  error "'$1' is not a version this project can compare${2:+; $2}"
  return 1
}

: <<'PUB_FUN'
Prints the version a tag name carries, whichever form the tag takes: the
repository may write its tags bare or v-prefixed, and the version is the same
either way.

  versions__bare_version "v3.1.0"  ->  3.1.0
  versions__bare_version "3.1.0"   ->  3.1.0
PUB_FUN
versions__bare_version() {
  printf '%s\n' "${1#v}"
}

: <<'PUB_FUN'
Checks whether or not the semver version passed is a release version

Example:
- 1.0.0 -> true
- 0.4.2 -> true
- 12.20.0-alpha.1 -> false
- 1.0.0-rc.20 -> false
PUB_FUN
versions__is_release_version() {
  __versions__is_release_version__parsed="$(versions__parse_version "$1")" || __versions__is_release_version__parsed="$(@obj)"
  __versions__is_release_version__pre_type="$(@get "$__versions__is_release_version__parsed" '.pre_type' '')"
  ! @defined "$__versions__is_release_version__pre_type"
}

: <<'PUB_FUN'
Gets the type of release this version represents

Example:
- 1.0.0 -> major
- 1.4.0 -> minor
- 1.4.2 -> patch
- 1.4.3-dev.1 -> dev
- 1.4.3-alpha.1 -> alpha
- etc
PUB_FUN
versions__get_release_type() {
  __versions__get_release_type__parsed="$(versions__parse_version "$1")" || __versions__get_release_type__parsed="$(@obj)"

  @let "$__versions__get_release_type__parsed" __versions__get_release_type__ pre_type patch minor
  @defined "$__versions__get_release_type__patch" || __versions__get_release_type__patch=0
  @defined "$__versions__get_release_type__minor" || __versions__get_release_type__minor=0

  if @defined "$__versions__get_release_type__pre_type"; then
    echo "$__versions__get_release_type__pre_type"
    return
  fi

  if [ "$__versions__get_release_type__patch" -gt 0 ]; then
    printf '%s\n' "$versions__LEVEL_PATCH"
  elif [ "$__versions__get_release_type__minor" -gt 0 ]; then
    printf '%s\n' "$versions__LEVEL_MINOR"
  else
    printf '%s\n' "$versions__LEVEL_MAJOR"
  fi
  @unlet __versions__get_release_type__ pre_type patch minor
}

: <<'FUN'
Maps a prerelease channel to its precedence rank (higher means more confident).
Unknown channels rank 0. Backed by a struct literal read through the structs API.
FUN
__versions__precedence() {
  @get '{"dev":0,"alpha":1,"beta":2,"rc":3}' "$1" 0
}

: <<'PUB_FUN'
Returns 0 if the version's prerelease channel is at or above the given
threshold, or if the version is a stable release. Returns 1 otherwise.

Channels ordered: dev(0) < alpha(1) < beta(2) < rc(3) < stable.

Usage:
  versions__version_meets_confidence "1.0.0-beta.1" "beta"   # -> 0 (true)
  versions__version_meets_confidence "1.0.0-alpha.2" "beta"   # -> 1 (false)
  versions__version_meets_confidence "1.0.0" "beta"            # -> 0 (true, stable)
PUB_FUN
versions__version_meets_confidence() {
  __versions__version_meets_confidence__parsed="$(versions__parse_version "$1")" || return 1

  __versions__version_meets_confidence__pre_type="$(@get "$__versions__version_meets_confidence__parsed" '.pre_type' '')"
  if ! @defined "$__versions__version_meets_confidence__pre_type"; then
    return 0
  fi

  [ "$(__versions__precedence "$__versions__version_meets_confidence__pre_type")" \
    -ge "$(__versions__precedence "$2")" ]
}

: <<'PUB_FUN'
  Compares two semver strings. This also accounts for prerelease precedence and increments:
    - dev.1 < dev.2
    - dev.2 < alpha.2 < beta.2 < rc.1

  Returns: -1 if left > right, 1 if left < right, 0 if equal.
PUB_FUN
versions__compare_versions() {
  if [ -z "$1" ] && [ -n "$2" ]; then
    printf '%s\n' 1
    return
  elif [ -n "$1" ] && [ -z "$2" ]; then
    printf '%s\n' -1
    return
  elif [ -z "$1" ] && [ -z "$2" ]; then
    printf '%s\n' 0
    return
  fi

  __versions__compare_versions__left="$(versions__parse_version "$1")"
  __versions__compare_versions__right="$(versions__parse_version "$2")"

  # Both sides carry the same three fields under the one prefix a binding
  # may take, so each side is read out under its own name before the next.
  @let "$__versions__compare_versions__left" __versions__compare_versions__ major minor patch
  __versions__compare_versions__left_major="$__versions__compare_versions__major"
  __versions__compare_versions__left_minor="$__versions__compare_versions__minor"
  __versions__compare_versions__left_patch="$__versions__compare_versions__patch"
  @unlet __versions__compare_versions__ major minor patch

  @let "$__versions__compare_versions__right" __versions__compare_versions__ major minor patch
  __versions__compare_versions__right_major="$__versions__compare_versions__major"
  __versions__compare_versions__right_minor="$__versions__compare_versions__minor"
  __versions__compare_versions__right_patch="$__versions__compare_versions__patch"
  @unlet __versions__compare_versions__ major minor patch

  __versions__compare_versions__result="$(__versions__compare_components \
    "$__versions__compare_versions__left_major" \
    "$__versions__compare_versions__right_major")"
  if [ "$__versions__compare_versions__result" -ne 0 ]; then
    printf '%s\n' "$__versions__compare_versions__result"
    return
  fi

  __versions__compare_versions__result="$(__versions__compare_components \
    "$__versions__compare_versions__left_minor" \
    "$__versions__compare_versions__right_minor")"
  if [ "$__versions__compare_versions__result" -ne 0 ]; then
    printf '%s\n' "$__versions__compare_versions__result"
    return
  fi

  __versions__compare_versions__result="$(__versions__compare_components \
    "$__versions__compare_versions__left_patch" \
    "$__versions__compare_versions__right_patch")"
  if [ "$__versions__compare_versions__result" -ne 0 ]; then
    printf '%s\n' "$__versions__compare_versions__result"
    return
  fi

  __versions__compare_prerelease "$__versions__compare_versions__left" "$__versions__compare_versions__right"
}

: <<'PUB_FUN'
Prints true when LEFT is a newer version than RIGHT, false when it is the same
version or an older one. Prerelease precedence counts, as it does for
versions__compare_versions.

  versions__version_is_newer "3.0.0-dev.34" "3.0.0-dev.33"  ->  true
  versions__version_is_newer "3.0.0-dev.33" "3.0.0-dev.34"  ->  false
  versions__version_is_newer "3.0.0" "3.0.0"                ->  false
PUB_FUN
versions__version_is_newer() {
  __versions__version_is_newer__order="$(versions__compare_versions "$1" "$2")"
  @equals "$__versions__version_is_newer__order" "$(@int -1)"
}

__versions__compare_components() {
  if [ "$1" -gt "$2" ]; then
    printf '%s\n' -1
  elif [ "$1" -lt "$2" ]; then
    printf '%s\n' 1
  else
    printf '%s\n' 0
  fi
}

__versions__compare_prerelease_type() {
  __versions__compare_prerelease_type__left="$1"
  __versions__compare_prerelease_type__right="$2"

  if [ -z "$__versions__compare_prerelease_type__left" ] && [ -n "$__versions__compare_prerelease_type__right" ]; then
    printf '%s\n' -1
  elif [ -n "$__versions__compare_prerelease_type__left" ] && [ -z "$__versions__compare_prerelease_type__right" ]; then
    printf '%s\n' 1
  elif [ -z "$__versions__compare_prerelease_type__left" ] && [ -z "$__versions__compare_prerelease_type__right" ]; then
    printf '%s\n' 0
  else
    __versions__compare_components \
      "$(__versions__precedence "$__versions__compare_prerelease_type__left")" \
      "$(__versions__precedence "$__versions__compare_prerelease_type__right")"
  fi
}

__versions__compare_prerelease() {
  __versions__compare_prerelease__left="$1"
  __versions__compare_prerelease__right="$2"

  # Both sides carry the same two fields under the one prefix a binding may
  # take, so each side is read out under its own name before the next.
  @let "$__versions__compare_prerelease__left" __versions__compare_prerelease__ pre_type pre_inc
  @defined "$__versions__compare_prerelease__pre_inc" \
    || __versions__compare_prerelease__pre_inc=0
  __versions__compare_prerelease__left_type="$__versions__compare_prerelease__pre_type"
  __versions__compare_prerelease__left_inc="$__versions__compare_prerelease__pre_inc"
  @unlet __versions__compare_prerelease__ pre_type pre_inc

  @let "$__versions__compare_prerelease__right" __versions__compare_prerelease__ pre_type pre_inc
  @defined "$__versions__compare_prerelease__pre_inc" \
    || __versions__compare_prerelease__pre_inc=0
  __versions__compare_prerelease__right_type="$__versions__compare_prerelease__pre_type"
  __versions__compare_prerelease__right_inc="$__versions__compare_prerelease__pre_inc"
  @unlet __versions__compare_prerelease__ pre_type pre_inc

  __versions__compare_prerelease__result="$(__versions__compare_prerelease_type \
    "$__versions__compare_prerelease__left_type" \
    "$__versions__compare_prerelease__right_type")"
  if [ "$__versions__compare_prerelease__result" -ne 0 ]; then
    printf '%s\n' "$__versions__compare_prerelease__result"
    return
  fi

  __versions__compare_components \
    "$__versions__compare_prerelease__left_inc" \
    "$__versions__compare_prerelease__right_inc"
}

: <<'PUB_FUN'
  Gets the latest tagged version from git. This can be either a pre-release or full release.

  If there is no previous tag, this returns "0.0.0". Otherwise, it will get the current tag
  with the leading 'v' stripped.
PUB_FUN
versions__latest_version() {
  # Only tags that look like versions, bare or v-prefixed: a repository may
  # also carry tags naming a tool or a nightly, and those are not releases.
  __versions__latest_version__tag="$(git describe --tags --abbrev=0 --match '[0-9]*' --match 'v[0-9]*' 2>/dev/null || echo "v0.0.0")"

  versions__bare_version "$__versions__latest_version__tag"
}

: <<'PUB_FUN'
  Prints the name of the tag that records VERSION, in whichever form the
  repository wrote it: the bare version first, then the v-prefixed one, so a
  repository that has moved from one form to the other resolves either way.
  Empty when neither exists, and empty for anything that is not a version:
  a tag naming a tool or a nightly is not a release, whatever it is called.

  Usage: versions__tag_for_version "0.8.0"  # -> "v0.8.0" where the repository tags with the prefix
PUB_FUN
versions__tag_for_version() {
  versions__is_valid_semver "$1" || return 0

  if git rev-parse -q --verify "refs/tags/$1" >/dev/null 2>&1; then
    printf '%s\n' "$1"
    return 0
  fi
  if git rev-parse -q --verify "refs/tags/v$1" >/dev/null 2>&1; then
    printf 'v%s\n' "$1"
    return 0
  fi

  return 0
}

: <<'PUB_FUN'
  Prints true when a tag spelled exactly NAME is in the repository, false
  otherwise. The name is asked about as written, so a caller that cares which
  spelling is taken gets that answer rather than versions__tag_for_version's, which
  reports whichever spelling records a version.

  A tag no branch reaches is invisible to versions__latest_version, which reads the
  newest release with git describe, so a name already taken has to be asked
  about in its own right.

  Usage: versions__tag_exists "v0.8.0"  # -> true
PUB_FUN
versions__tag_exists() {
  @succeeds git show-ref --verify --quiet "refs/tags/$1"
}

: <<'PUB_FUN'
  ISO-8601 timestamp of the latest tag (the one versions__latest_version resolves to),
  whether the repository wrote it bare or v-prefixed.

  Echoes empty, and says so on stderr, when no tag records that version, which
  is the case with no tags at all (versions__latest_version is then "0.0.0"), so a caller
  bounding a "since the last release" window knows the window is open.

  Usage: versions__latest_tag_date  # -> "2026-06-17T12:40:00+00:00"
PUB_FUN
versions__latest_tag_date() {
  __versions__latest_tag_date__version="$(versions__latest_version)"
  __versions__latest_tag_date__tag="$(versions__tag_for_version "$__versions__latest_tag_date__version")"
  if ! @defined "$__versions__latest_tag_date__tag"; then
    log "no tag named ${__versions__latest_tag_date__version} or v${__versions__latest_tag_date__version}: no date to bound the window with"
    return 0
  fi

  git__tag_date "$__versions__latest_tag_date__tag"
}

: <<'FUN'
  Prints the repository's semver tags newest first, any leading 'v' stripped,
  so a repository that tags bare and one that tags v-prefixed read the same.
  Ordered by the numeric parts; prerelease types of one target keep name order.

  Usage: __versions__versions_desc  # -> 1.2.0-dev.1, 1.1.0, 1.0.0, ...
FUN
__versions__versions_desc() {
  git tag -l \
    | sed 's/^v//' \
    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z]+(\.[0-9]+)?)?$' \
    | sort -t. -k1,1nr -k2,2nr -k3,3nr -k4,4nr
}

: <<'PUB_FUN'
  Gets the latest release version tag from git (no pre-release suffix), bare or
  v-prefixed. Matches 1.0.0 and v0.5.0 but not v1.0.0-alpha or 1.0.0-rc1.
  Returns the version without the 'v' prefix, or empty string if no release tags exist.
PUB_FUN
versions__latest_release_version() {
  __versions__versions_desc | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | head -1
}

: <<'PUB_FUN'
  Gets the latest pre-release version tag from git (has a - suffix), bare or
  v-prefixed. Matches 1.0.0-alpha, v1.0.0-rc1, 0.5.0-beta.1.
  Returns the version without the 'v' prefix, or empty string if no pre-release tags exist.
PUB_FUN
versions__latest_prerelease_version() {
  __versions__versions_desc | grep -E '^[0-9]+\.[0-9]+\.[0-9]+-' | head -1
}

: <<'PUB_FUN'
  Gets the latest 0.x.x release version tag from git (genesis/unfinished), bare
  or v-prefixed. Matches 0.0.1 and v0.5.0 but not 0.1.0-alpha.
  Returns the version without the 'v' prefix, or empty string if no 0.x.x release tags exist.
PUB_FUN
versions__latest_zero_version() {
  __versions__versions_desc | grep -E '^0\.[0-9]+\.[0-9]+$' | head -1
}

: <<'PUB_FUN'
Returns a JSON array of commit objects between two tags.
Each object contains {hash, message, review_number}.

Usage: versions__list_commits "v0.0.1-dev.1" "v0.0.1-dev.2"
PUB_FUN
versions__list_commits() {
  __versions__list_commits__begin="$1"
  __versions__list_commits__end="$2"

  __versions__list_commits__lines="$(git log --oneline --no-merges "${__versions__list_commits__begin}..${__versions__list_commits__end}")"
  if ! @defined "$__versions__list_commits__lines"; then
    @arr
    return
  fi

  # Pipe into the loop (no here-strings/process substitution) and echo the
  # accumulated array from inside the subshell so it reaches stdout.
  printf '%s\n' "$__versions__list_commits__lines" | {
    objects="$(@arr)"
    while IFS= read -r line; do
      hash="${line%% *}"
      message="${line#* }"
      review_number="$(__versions__extract_review_number "$message")"

      objects="$(@push "$objects" "$(
        @obj \
          '.hash' "$hash" \
          '.message' "$message" \
          '.review_number' "$review_number"
      )")"
    done
    printf '%s\n' "$objects"
  }
}

:<<'FUN'
Extracts the first "#<n>" code-review reference from a commit message,
echoing the bare number. Echoes the JSON token "null" when none is present.
FUN
__versions__extract_review_number() {
  __versions__extract_review_number__match="$(printf '%s' "$1" | grep -oE '#[0-9]+' | head -n1)"
  if @defined "$__versions__extract_review_number__match"; then
    printf '%s' "${__versions__extract_review_number__match#\#}"
  else
    printf 'null'
  fi
}

: <<'PUB_FUN'
Finds the tag immediately before the given tag in git history.

Usage: versions__previous_tag "v0.0.1-dev.3"  # -> "v0.0.1-dev.2"
PUB_FUN
versions__previous_tag() {
  git describe --tags --abbrev=0 "${1:-HEAD}^" 2>/dev/null
}

: <<'PUB_FUN'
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
PUB_FUN
versions__previous_channel_tag() {
  __versions__previous_channel_tag__current="$1"
  __versions__previous_channel_tag__stripped="${__versions__previous_channel_tag__current#v}"
  __versions__previous_channel_tag__parsed="$(versions__parse_version "$__versions__previous_channel_tag__stripped")"
  __versions__previous_channel_tag__type="$(versions__get_release_type "$__versions__previous_channel_tag__stripped")"

  git tag --sort=-v:refname | {
    while IFS= read -r tag; do
      [ -z "$tag" ] && continue
      versions__is_valid_semver "$tag" || continue
      [ "$(versions__compare_versions "${tag#v}" "$__versions__previous_channel_tag__stripped")" = "1" ] || continue

      __versions__previous_channel_tag__same_channel="$(__versions__is_same_channel \
        "${tag#v}" "$__versions__previous_channel_tag__parsed" "$__versions__previous_channel_tag__type")" || return 1
      if @is_true "$__versions__previous_channel_tag__same_channel"; then
        printf '%s\n' "$tag"
        break
      fi
    done
  }
}

: <<'PUB_FUN'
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
PUB_FUN
versions__get_relevant_baseline_tag() {
  __versions__get_relevant_baseline_tag__current="$1"
  __versions__get_relevant_baseline_tag__stripped="${__versions__get_relevant_baseline_tag__current#v}"
  __versions__get_relevant_baseline_tag__parsed="$(versions__parse_version "$__versions__get_relevant_baseline_tag__stripped")" || return 1

  if versions__is_release_version "$__versions__get_relevant_baseline_tag__stripped"; then
    versions__previous_channel_tag "$__versions__get_relevant_baseline_tag__current"
    return
  fi

  # Prefer same-channel baseline (e.g. alpha.1 for alpha.2), falling back
  # to cross-channel within the same target release (e.g. alpha.8 for rc.1
  # when no earlier rc exists).
  __versions__get_relevant_baseline_tag__same_channel="$(versions__previous_channel_tag "$__versions__get_relevant_baseline_tag__current")"
  if @defined "$__versions__get_relevant_baseline_tag__same_channel"; then
    printf '%s\n' "$__versions__get_relevant_baseline_tag__same_channel"
    return
  fi

  __versions__get_relevant_baseline_tag__match="$(
    git tag --sort=-v:refname | {
      while IFS= read -r tag; do
        [ -z "$tag" ] && continue
        versions__is_valid_semver "$tag" || continue
        [ "$(versions__compare_versions "${tag#v}" "$__versions__get_relevant_baseline_tag__stripped")" = "1" ] || continue
        __versions__get_relevant_baseline_tag__same_target="$(__versions__is_same_target_release \
          "${tag#v}" "$__versions__get_relevant_baseline_tag__parsed")" || return 1
        @is_true "$__versions__get_relevant_baseline_tag__same_target" || continue
        printf '%s\n' "$tag"
        break
      done
    }
  )"
  if @defined "$__versions__get_relevant_baseline_tag__match"; then
    printf '%s\n' "$__versions__get_relevant_baseline_tag__match"
    return
  fi

  @let "$__versions__get_relevant_baseline_tag__parsed" __versions__get_relevant_baseline_tag__ major minor patch
  versions__previous_channel_tag "v$__versions__get_relevant_baseline_tag__major.$__versions__get_relevant_baseline_tag__minor.$__versions__get_relevant_baseline_tag__patch"
  __versions__get_relevant_baseline_tag__status=$?
  @unlet __versions__get_relevant_baseline_tag__ major minor patch
  return "$__versions__get_relevant_baseline_tag__status"
}

: <<'PUB_FUN'
Returns the hash of the repository's initial commit.

Usage: versions__initial_commit  # -> "abc123..."
PUB_FUN
versions__initial_commit() {
  git rev-list --max-parents=0 HEAD
}

:<<'FUN'
Prints the struct boolean for whether <tag_version> belongs to the same channel
as <cur_struct>, per the release type (dev/alpha/beta/rc | patch | minor |
major). A channel this module does not know how to match answers false; a
<tag_version> versions__parse_version rejects fails.

Usage: if @is_true "$(__versions__is_same_channel "1.2.3" "$current" patch)"; then ... fi
FUN
__versions__is_same_channel() {
  __versions__is_same_channel__candidate="$(versions__parse_version "$1")" || return 1

  case "$3" in
    dev|alpha|beta|rc)
      __versions__same_prerelease_channel "$__versions__is_same_channel__candidate" "$2"
      ;;
    "$versions__LEVEL_PATCH")
      __versions__same_patch_channel "$__versions__is_same_channel__candidate" "$2"
      ;;
    "$versions__LEVEL_MINOR")
      __versions__same_minor_channel "$__versions__is_same_channel__candidate" "$2"
      ;;
    "$versions__LEVEL_MAJOR")
      __versions__same_major_channel "$__versions__is_same_channel__candidate" "$2"
      ;;
    *)
      @false
      ;;
  esac
}

: <<'FUN'
Prints the struct boolean for whether the parsed <candidate> shares <field> with
the parsed <current>; <default> stands in for a field either lacks.

Usage: __versions__same_field "$candidate" "$current" '.pre_type' ''
FUN
__versions__same_field() {
  @succeeds [ "$(@get "$1" "$3" "${4:-}")" = "$(@get "$2" "$3" "${4:-}")" ]
}

: <<'FUN'
Prints the struct boolean for whether the parsed <candidate> is a final release
(carries no pre_type).
FUN
__versions__is_final_release() {
  @fails @defined "$(@get "$1" '.pre_type')"
}

: <<'FUN'
Same major.minor.patch and the same pre_type: the prerelease series a
dev/alpha/beta/rc tag advances within.
FUN
__versions__same_prerelease_channel() {
  if @is_true "$(__versions__same_target_release "$1" "$2")" \
    && @is_true "$(__versions__same_field "$1" "$2" '.pre_type' '')"; then
    @true
  else
    @false
  fi
}

: <<'FUN'
A final release in the same major.minor: the series a patch tag advances.
FUN
__versions__same_patch_channel() {
  if @is_true "$(__versions__same_field "$1" "$2" '.major')" \
    && @is_true "$(__versions__same_field "$1" "$2" '.minor')" \
    && @is_true "$(__versions__is_final_release "$1")"; then
    @true
  else
    @false
  fi
}

: <<'FUN'
A final x.y.0 in the same major: the series a minor tag advances.
FUN
__versions__same_minor_channel() {
  if @is_true "$(__versions__same_field "$1" "$2" '.major')" \
    && [ "$(@get "$1" '.patch')" = "0" ] \
    && @is_true "$(__versions__is_final_release "$1")"; then
    @true
  else
    @false
  fi
}

: <<'FUN'
A final x.0.0: the series a major tag advances.
FUN
__versions__same_major_channel() {
  @let "$1" __versions__same_major_channel__ minor patch
  if [ "$__versions__same_major_channel__minor" = "0" ] \
    && [ "$__versions__same_major_channel__patch" = "0" ] \
    && @is_true "$(__versions__is_final_release "$1")"; then
    @true
  else
    @false
  fi
  @unlet __versions__same_major_channel__ minor patch
}

: <<'FUN'
Prints the struct boolean for whether the parsed <candidate> targets the same
major.minor.patch as the parsed <current>.

Usage: __versions__same_target_release "$candidate" "$current"
FUN
__versions__same_target_release() {
  if @is_true "$(__versions__same_field "$1" "$2" '.major')" \
    && @is_true "$(__versions__same_field "$1" "$2" '.minor')" \
    && @is_true "$(__versions__same_field "$1" "$2" '.patch')"; then
    @true
  else
    @false
  fi
}

: <<'FUN'
Prints the struct boolean for whether <tag_version> targets the same
major.minor.patch as the parsed <cur_struct>; fails on a <tag_version>
versions__parse_version rejects.

Usage: if @is_true "$(__versions__is_same_target_release "1.2.3" "$current")"; then ... fi
FUN
__versions__is_same_target_release() {
  __versions__is_same_target_release__candidate="$(versions__parse_version "$1")" || return 1
  __versions__same_target_release "$__versions__is_same_target_release__candidate" "$2"
}
