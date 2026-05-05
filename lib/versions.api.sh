#!/usr/bin/env bash

: <<'DOC'
API for working with semver versions and git tags.
DOC

: <<'DOC'
Maps prerelease indicators to their relative importance. Higher number means
higher precedence.
DOC
declare -gA __versions_api__precedence=(
  [dev]=0
  [alpha]=1
  [beta]=2
  [rc]=3
)

# ============================================================================
# Parsing
# ============================================================================

: <<'DOC'
  Parses a semver string into its components using a nameref to an associative array.

  Usage:
    local -A version
    parse_version "1.2.3-alpha.4" version

    echo "${version[major]}"      # 1
    echo "${version[minor]}"      # 2
    echo "${version[patch]}"      # 3
    echo "${version[pre_type]}"   # alpha
    echo "${version[pre_inc]}"    # 4
DOC
function parse_version() {
  local __ver__="$1"
  local -n __result__=$2
  local major minor patch pre_type="" pre_inc=""

  if ! is_valid_semver "$__ver__"; then
    warn "'$__ver__' is not a valid semver version for this project"
    return 1
  fi

  major="${__ver__%%.*}"; __ver__="${__ver__#*.}"
  minor="${__ver__%%.*}"; __ver__="${__ver__#*.}"
  patch="${__ver__%%-*}"

  if [[ "$__ver__" == *-* ]]; then
    local pre="${__ver__#*-}"
    pre_type="${pre%%.*}"
    pre_inc="${pre##*.}"
  fi

  __result__[major]="$major"
  __result__[minor]="$minor"
  __result__[patch]="$patch"
  __result__[pre_type]="$pre_type"
  __result__[pre_inc]="$pre_inc"
}

# ============================================================================
# Validation
# ============================================================================

: <<'DOC'
Checks whether the provided string is valid project semver
DOC
function is_valid_semver() {
  local version="$1"
  local regex_semver='^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z]+(\.[0-9]+)?)?$'
  local regex_semver_git_tag="^v${regex_semver#^}"  # ^v[0-9]+...

  [[
    "$version" =~ $regex_semver ||
    "$version" =~ $regex_semver_git_tag
  ]]
}

: <<'DOC'
Checks whether or not the semver version passed is a release version

Example:
- 1.0.0 -> true
- 0.4.2 -> true
- 12.20.0-alpha.1 -> false
- 1.0.0-rc.20 -> false
DOC
function is_release_version() {
  local -A version
  parse_version "$1" version
  [[ -z "${version[pre_type]}" ]]
}

: <<'DOC'
Gets the type of release this version represents

Example:
- 1.0.0 -> major
- 1.4.0 -> minor
- 1.4.2 -> patch
- 1.4.3-dev.1 -> dev
- 1.4.3-alpha.1 -> alpha
- etc
DOC
function get_release_type() {
  local -A ver
  parse_version "$1" ver

  if [[ -n "${ver[pre_type]}" ]]; then
    echo "${ver[pre_type]}"
    return
  fi

  if ((ver[patch] > 0)); then
    echo "patch"
  elif ((ver[minor] > 0)); then
    echo "minor"
  else
    echo "major"
  fi
}

# ============================================================================
# Confidence gate
# ============================================================================

: <<'DOC'
Returns 0 if the version's prerelease channel is at or above the given
threshold, or if the version is a stable release. Returns 1 otherwise.

Channels ordered: dev(0) < alpha(1) < beta(2) < rc(3) < stable.

Usage:
  version_meets_confidence "1.0.0-beta.1" "beta"   # -> 0 (true)
  version_meets_confidence "1.0.0-alpha.2" "beta"   # -> 1 (false)
  version_meets_confidence "1.0.0" "beta"            # -> 0 (true, stable)
DOC
function version_meets_confidence() {
  local version="$1" threshold="$2"
  local -A ver

  parse_version "$version" ver || return 1

  if [[ -z "${ver[pre_type]}" ]]; then
    return 0
  fi

  local ver_prec="${__versions_api__precedence[${ver[pre_type]}]:-0}"
  local gate_prec="${__versions_api__precedence[$threshold]:-0}"

  (( ver_prec >= gate_prec ))
}

# ============================================================================
# Comparison
# ============================================================================

: <<'DOC'
  Compares two semver strings. This also accounts for prerelease precedence and increments:
    - dev.1 < dev.2
    - dev.2 < alpha.2 < beta.2 < rc.1

  Returns: -1 if left > right, 1 if left < right, 0 if equal.
DOC
function compare_versions() {
  local -A left right
  local result

  if [[ -z "$1" && -n "$2" ]]; then
    echo 1
    return
  elif [[ -n "$1" && -z "$2" ]]; then
    echo -1
    return
  elif [[ -z "$1" && -z "$2" ]]; then
    echo 0
    return
  fi

  parse_version "$1" left
  parse_version "$2" right

  # Compare major.minor.patch
  # Major
  result="$(__versions_api__compare_components "${left[major]}" "${right[major]}")"
  if [[ "$result" -ne 0 ]]; then
    echo "$result"
    return
  fi

  # Minor
  result="$(__versions_api__compare_components "${left[minor]}" "${right[minor]}")"
  if [[ "$result" -ne 0 ]]; then
    echo "$result"
    return
  fi

  # Patch
  result="$(__versions_api__compare_components "${left[patch]}" "${right[patch]}")"
  if [[ "$result" -ne 0 ]]; then
    echo "$result"
    return
  fi

  # Compare pre-release (release > prerelease)
  __versions_api__compare_prerelease left right
}

function __versions_api__compare_components() {
  local left="$1" right="$2"

  if (( left > right )); then
    echo -1
  elif (( left < right )); then
    echo 1
  else
    echo 0
  fi
}

function __versions_api__compare_prerelease_type() {
  local left_type="$1" right_type="$2"

  # Release (empty pre_type) > prerelease
  if [[ -z "$left_type" && -n "$right_type" ]]; then
    echo -1
  elif [[ -n "$left_type" && -z "$right_type" ]]; then
    echo 1
  elif [[ -z "$left_type" && -z "$right_type" ]]; then
    echo 0
  else
    # Compare by precedence
    local left_prec="${__versions_api__precedence[$left_type]:-0}"
    local right_prec="${__versions_api__precedence[$right_type]:-0}"
    __versions_api__compare_components "$left_prec" "$right_prec"
  fi
}

function __versions_api__compare_prerelease() {
  local -n _left="$1" _right="$2"
  local result

  result="$(__versions_api__compare_prerelease_type "${_left[pre_type]}" "${_right[pre_type]}")"
  if [[ "$result" -ne 0 ]]; then
    echo "$result"
    return
  fi

  # Same type, compare increment
  __versions_api__compare_components "${_left[pre_inc]}" "${_right[pre_inc]}"
}

# ============================================================================
# Git Tag Queries
# ============================================================================

: <<'DOC'
  Gets the latest tagged version from git. This can be either a pre-release or full release.

  If there is no previous tag, this returns "0.0.0". Otherwise, it will get the current tag
  with the leading 'v' stripped.
DOC
function latest_version() {
  local latest_tag semver

  latest_tag="$(git describe --tags --abbrev=0 2>/dev/null || echo "v0.0.0")"

  # Strip leading 'v' if there is one
  semver="${latest_tag#v}"
  echo "$semver"
}

: <<'DOC'
  Gets the latest release version tag from git (no pre-release suffix).
  Matches tags like v1.0.0, v0.5.0 but not v1.0.0-alpha or v1.0.0-rc1.
  Returns the version without the 'v' prefix, or empty string if no release tags exist.
DOC
function latest_release_version() {
  local latest_tag semver

  latest_tag="$(git tag --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -1)"

  # Strip leading 'v' if there is one
  semver="${latest_tag#v}"
  echo "$semver"
}

: <<'DOC'
  Gets the latest pre-release version tag from git (has a - suffix).
  Matches tags like v1.0.0-alpha, v1.0.0-rc1, v0.5.0-beta.1
  Returns the version without the 'v' prefix, or empty string if no pre-release tags exist.
DOC
function latest_prerelease_version() {
  local latest_tag semver

  latest_tag="$(git tag --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+-' | head -1)"

  # Strip leading 'v' if there is one
  semver="${latest_tag#v}"
  echo "$semver"
}

: <<'DOC'
  Gets the latest v0.x.x release version tag from git (genesis/unfinished).
  Matches tags like v0.0.1, v0.5.0 but not v0.1.0-alpha.
  Returns the version without the 'v' prefix, or empty string if no v0.x.x release tags exist.
DOC
function latest_zero_version() {
  local latest_tag semver

  latest_tag="$(git tag --sort=-v:refname | grep -E '^v0\.[0-9]+\.[0-9]+$' | head -1)"

  # Strip leading 'v' if there is one
  semver="${latest_tag#v}"
  echo "$semver"
}


:<<'DOC'
Returns a JSON array of commit objects between two tags.
Each object contains {hash, message}.

Usage: list_commits "v0.0.1-dev.1" "v0.0.1-dev.2"
DOC
function list_commits() {
  local begin="$1" end="$2"
  local pr_rgx="\#([0-9]+)"

  local lines objects

  lines="$(git log --oneline --no-merges "${begin}..${end}")"
  if [[ -z "$lines" ]]; then
    echo "[]"
    return
  fi

  objects="[]"
  while IFS= read -r line; do
    local hash="${line%% *}"
    local message="${line#* }"
    local pr_number="null"

    if [[ "$message" =~ $pr_rgx ]]; then
      pr_number="${BASH_REMATCH[1]}"
    fi

    objects="$(jq_push "$objects" "$(
      jq_set "{}" \
        '.hash' "$hash" \
        '.message' "$message" \
        '.pr_number' "$pr_number"
    )")"
  done <<< "$lines"

  echo "$objects"
}

:<<'DOC'
Finds the tag immediately before the given tag in git history.

Usage: previous_tag "v0.0.1-dev.3"  # -> "v0.0.1-dev.2"
DOC
function previous_tag() {
  local current="${1:-HEAD}"
  git describe --tags --abbrev=0 "${current}^" 2>/dev/null
}

:<<'DOC'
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
DOC
function previous_channel_tag() {
  local current="$1"
  local stripped="${current#v}"
  # shellcheck disable=SC2034
  local -A cur
  parse_version "$stripped" cur

  local release_type
  release_type="$(get_release_type "$stripped")"

  local tag
  while IFS= read -r tag; do
    [[ -z "$tag" ]] && continue
    is_valid_semver "$tag" || continue

    local cmp
    cmp="$(compare_versions "${tag#v}" "$stripped")"
    [[ "$cmp" != "1" ]] && continue

    if __versions_api__is_same_channel "${tag#v}" cur "$release_type"; then
      echo "$tag"
      return
    fi
  done < <(git tag --sort=-v:refname)
}

:<<'DOC'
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
DOC
function get_relevant_baseline_tag() {
  local current="$1"
  local stripped="${current#v}"
  local -A cur

  parse_version "$stripped" cur || return 1

  if is_release_version "$stripped"; then
    previous_channel_tag "$current"
    return
  fi

  # Prefer same-channel baseline (e.g. alpha.1 for alpha.2), falling back
  # to cross-channel within the same target release (e.g. alpha.8 for rc.1
  # when no earlier rc exists).
  local same_channel
  same_channel="$(previous_channel_tag "$current")"
  if [[ -n "$same_channel" ]]; then
    echo "$same_channel"
    return
  fi

  local tag cmp
  while IFS= read -r tag; do
    [[ -z "$tag" ]] && continue
    is_valid_semver "$tag" || continue
    cmp="$(compare_versions "${tag#v}" "$stripped")"
    [[ "$cmp" == "1" ]] || continue
    __versions_api__is_same_target_release "${tag#v}" cur || continue
    echo "$tag"
    return
  done < <(git tag --sort=-v:refname)

  previous_channel_tag "v${cur[major]}.${cur[minor]}.${cur[patch]}"
}

:<<'DOC'
Returns the hash of the repository's initial commit.

Usage: initial_commit  # -> "abc123..."
DOC
function initial_commit() {
  git rev-list --max-parents=0 HEAD
}

function __versions_api__is_same_channel() {
  local tag_version="$1"
  local -n __chan_cur__="$2"
  local release_type="$3"

  local -A candidate
  if ! parse_version "$tag_version" candidate; then
    return 1
  fi

  case "$release_type" in
    dev|alpha|beta|rc)
      [[ "${candidate[major]}" == "${__chan_cur__[major]}" &&
         "${candidate[minor]}" == "${__chan_cur__[minor]}" &&
         "${candidate[patch]}" == "${__chan_cur__[patch]}" &&
         "${candidate[pre_type]}" == "${__chan_cur__[pre_type]}" ]]
      ;;
    patch)
      [[ "${candidate[major]}" == "${__chan_cur__[major]}" &&
         "${candidate[minor]}" == "${__chan_cur__[minor]}" &&
         -z "${candidate[pre_type]}" ]]
      ;;
    minor)
      [[ "${candidate[major]}" == "${__chan_cur__[major]}" &&
         "${candidate[patch]}" == "0" &&
         -z "${candidate[pre_type]}" ]]
      ;;
    major)
      [[ "${candidate[minor]}" == "0" &&
         "${candidate[patch]}" == "0" &&
         -z "${candidate[pre_type]}" ]]
      ;;
    *)
      return 1
      ;;
  esac
}

function __versions_api__is_same_target_release() {
  local tag_version="$1"
  local -n __target_cur__="$2"

  local -A candidate
  if ! parse_version "$tag_version" candidate; then
    return 1
  fi

  [[ "${candidate[major]}" == "${__target_cur__[major]}" &&
     "${candidate[minor]}" == "${__target_cur__[minor]}" &&
     "${candidate[patch]}" == "${__target_cur__[patch]}" ]]
}
