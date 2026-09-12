#!/bin/sh

import "$SHELLOPS_DIR/lib/tarball/api.sh"
import "$SHELLOPS_DIR/lib/http/api.sh"

: <<'DOC'
Homebrew formula generation and tap management.

Generates Ruby formula files for binary taps and handles
the clone/update/commit/push cycle for tap repositories.
DOC

HOMEBREW_METADATA_SCHEMA="${SHELLOPS_DIR}/lib/homebrew/formula_metadata.schema.json"

: <<'DOC'
Builds and validates a formula metadata JSON object.

Required:
  name     - formula/binary name
  version  - release version

Optional (pass empty string to omit):
  description - one-line description
  homepage    - project URL
  license     - SPDX identifier (defaults to MIT)
  bin         - binary filename if different from name

  homebrew_build_metadata "insights" "1.2.0" "Knowledge management" "https://..." "MIT" ""
DOC
homebrew_build_metadata() {
  __homebrew_build_metadata__description="${3:-}"
  __homebrew_build_metadata__homepage="${4:-}"
  __homebrew_build_metadata__bin_name="${6:-}"

  __homebrew_build_metadata__metadata="$(@obj '.name' "$1" '.version' "$2" '.license' "${5:-MIT}")"

  [ -n "$__homebrew_build_metadata__description" ] && __homebrew_build_metadata__metadata="$(@set "$__homebrew_build_metadata__metadata" '.description' "$__homebrew_build_metadata__description")"
  [ -n "$__homebrew_build_metadata__homepage" ] && __homebrew_build_metadata__metadata="$(@set "$__homebrew_build_metadata__metadata" '.homepage' "$__homebrew_build_metadata__homepage")"
  [ -n "$__homebrew_build_metadata__bin_name" ] && __homebrew_build_metadata__metadata="$(@set "$__homebrew_build_metadata__metadata" '.bin' "$__homebrew_build_metadata__bin_name")"

  if ! @validate "$__homebrew_build_metadata__metadata" "$HOMEBREW_METADATA_SCHEMA"; then
    return 1
  fi

  echo "$__homebrew_build_metadata__metadata"
}

: <<'DOC'
Generates a Homebrew formula (.rb) for a pre-built binary distributed
across macOS and Linux for both x86_64 and aarch64.

Computes SHA256 hashes from local tarballs in asset_dir.

Parameters:
  metadata  JSON object:
              name        - formula/binary name (e.g. "insights")
              version     - release version (e.g. "1.2.0")
              description - one-line description
              homepage    - project URL
              license     - SPDX identifier (e.g. "MIT")
              bin         - binary filename to install (defaults to name)
  asset_url - base URL where release tarballs are hosted
  asset_dir - local directory containing the tarballs (for SHA256 computation)

Writes the formula to stdout.

  homebrew_generate_formula "$metadata" "https://example.com/releases/v1.2.0" "./dist"
DOC
homebrew_generate_formula() {
  __homebrew_generate_formula__metadata="$1"
  __homebrew_generate_formula__asset_url="$2"
  __homebrew_generate_formula__asset_dir="$3"

  __homebrew_generate_formula__name="$(@get "$__homebrew_generate_formula__metadata" '.name')"
  __homebrew_generate_formula__version="$(@get "$__homebrew_generate_formula__metadata" '.version')"
  __homebrew_generate_formula__description="$(@get "$__homebrew_generate_formula__metadata" '.description')"
  __homebrew_generate_formula__homepage="$(@get "$__homebrew_generate_formula__metadata" '.homepage')"
  __homebrew_generate_formula__license="$(@get "$__homebrew_generate_formula__metadata" '.license')"
  __homebrew_generate_formula__bin_name="$(@get "$__homebrew_generate_formula__metadata" '.bin' "$__homebrew_generate_formula__name")"

  __homebrew_generate_formula__class_name="$(__homebrew__ruby_class_name "$__homebrew_generate_formula__name")"

  __homebrew_generate_formula__darwin_x86_sha="$(__homebrew__sha256_for "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "x86_64-apple-darwin" "$__homebrew_generate_formula__asset_dir")"
  __homebrew_generate_formula__darwin_arm_sha="$(__homebrew__sha256_for "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "aarch64-apple-darwin" "$__homebrew_generate_formula__asset_dir")"
  __homebrew_generate_formula__linux_x86_sha="$(__homebrew__sha256_for "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "x86_64-unknown-linux-gnu" "$__homebrew_generate_formula__asset_dir")"
  __homebrew_generate_formula__linux_arm_sha="$(__homebrew__sha256_for "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "aarch64-unknown-linux-gnu" "$__homebrew_generate_formula__asset_dir")"

  __homebrew_generate_formula__darwin_x86_url="${__homebrew_generate_formula__asset_url}/$(tarball_artifact_name "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "x86_64-apple-darwin")"
  __homebrew_generate_formula__darwin_arm_url="${__homebrew_generate_formula__asset_url}/$(tarball_artifact_name "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "aarch64-apple-darwin")"
  __homebrew_generate_formula__linux_x86_url="${__homebrew_generate_formula__asset_url}/$(tarball_artifact_name "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "x86_64-unknown-linux-gnu")"
  __homebrew_generate_formula__linux_arm_url="${__homebrew_generate_formula__asset_url}/$(tarball_artifact_name "$__homebrew_generate_formula__name" "$__homebrew_generate_formula__version" "aarch64-unknown-linux-gnu")"

  __homebrew_generate_formula__template="${SHELLOPS_DIR}/lib/homebrew/formula.rb.tmpl"

  sed \
    -e "s|{{class_name}}|${__homebrew_generate_formula__class_name}|g" \
    -e "s|{{description}}|${__homebrew_generate_formula__description}|g" \
    -e "s|{{homepage}}|${__homebrew_generate_formula__homepage}|g" \
    -e "s|{{version}}|${__homebrew_generate_formula__version}|g" \
    -e "s|{{license}}|${__homebrew_generate_formula__license}|g" \
    -e "s|{{bin_name}}|${__homebrew_generate_formula__bin_name}|g" \
    -e "s|{{darwin_arm_url}}|${__homebrew_generate_formula__darwin_arm_url}|g" \
    -e "s|{{darwin_arm_sha}}|${__homebrew_generate_formula__darwin_arm_sha}|g" \
    -e "s|{{darwin_x86_url}}|${__homebrew_generate_formula__darwin_x86_url}|g" \
    -e "s|{{darwin_x86_sha}}|${__homebrew_generate_formula__darwin_x86_sha}|g" \
    -e "s|{{linux_arm_url}}|${__homebrew_generate_formula__linux_arm_url}|g" \
    -e "s|{{linux_arm_sha}}|${__homebrew_generate_formula__linux_arm_sha}|g" \
    -e "s|{{linux_x86_url}}|${__homebrew_generate_formula__linux_x86_url}|g" \
    -e "s|{{linux_x86_sha}}|${__homebrew_generate_formula__linux_x86_sha}|g" \
    "$__homebrew_generate_formula__template"
}

__homebrew__sha256_for() {
  __homebrew__sha256_for__filename="$(tarball_artifact_name "$1" "$2" "$3")"
  __homebrew__sha256_for__filepath="${4}/${__homebrew__sha256_for__filename}"

  if [ ! -f "$__homebrew__sha256_for__filepath" ]; then
    error "tarball not found: ${__homebrew__sha256_for__filepath}"
    return 1
  fi

  sha256sum "$__homebrew__sha256_for__filepath" | cut -d' ' -f1
}

# Camelizes a kebab/snake name into a Ruby class name: split on -/_,
# capitalize each part, and join (e.g. "my-tool_x" -> "MyToolX").
__homebrew__ruby_class_name() {
  __homebrew__ruby_class_name__parts="$(@split "$(printf '%s\n' "$1" | tr -- '_' '-' | tr -- '-' '\n')")"
  @join "$(@map __homebrew__capitalize "$__homebrew__ruby_class_name__parts")" ""
}

__homebrew__capitalize() {
  __homebrew__capitalize__part="$(@unwrap "$1")"
  __homebrew__capitalize__head="$(printf '%.1s' "$__homebrew__capitalize__part" | tr '[:lower:]' '[:upper:]')"
  @wrap "${__homebrew__capitalize__head}${__homebrew__capitalize__part#?}"
}

: <<'DOC'
Clones or updates a tap repository, writes a formula, commits, and pushes.

Parameters:
  tap_url    - git clone URL of the tap repo
  formula_rb - the formula content (string, typically from homebrew_generate_formula)
  name       - formula name (used for the filename and commit message)
  version    - version string (used in the commit message)
  options    - optional JSON object:
                 branch     - branch to push to (default: "main")
                 dir        - working directory for the clone (default: mktemp -d)
                 git_name   - committer name (default: "Blizz")
                 git_email  - committer email (default: "blizz@kernelle-soft.com")

  homebrew_update_tap "$tap_url" "$formula_rb" "insights" "1.2.0"
DOC
homebrew_update_tap() {
  __homebrew_update_tap__tap_url="$1"
  __homebrew_update_tap__formula_rb="$2"
  __homebrew_update_tap__name="$3"
  __homebrew_update_tap__version="$4"
  __homebrew_update_tap__options="${5:-}"
  [ -n "$__homebrew_update_tap__options" ] || __homebrew_update_tap__options="$(@obj)"

  __homebrew_update_tap__branch="$(@get "$__homebrew_update_tap__options" '.branch' 'main')"
  __homebrew_update_tap__workdir="$(@get "$__homebrew_update_tap__options" '.dir' '')"
  __homebrew_update_tap__git_name="$(@get "$__homebrew_update_tap__options" '.git_name' 'Blizz')"
  __homebrew_update_tap__git_email="$(@get "$__homebrew_update_tap__options" '.git_email' 'blizz@kernelle-soft.com')"

  if ! @defined "$__homebrew_update_tap__workdir"; then
    __homebrew_update_tap__workdir="$(mktemp -d)"
  fi

  __homebrew__clone "$__homebrew_update_tap__tap_url" "$__homebrew_update_tap__workdir"
  __homebrew__checkout "$__homebrew_update_tap__workdir" "$__homebrew_update_tap__branch"
  __homebrew__configure_identity "$__homebrew_update_tap__workdir" "$__homebrew_update_tap__git_name" "$__homebrew_update_tap__git_email"
  __homebrew__write_formula "$__homebrew_update_tap__workdir" "$__homebrew_update_tap__name" "$__homebrew_update_tap__formula_rb"
  __homebrew__commit_and_push "$__homebrew_update_tap__workdir" "$__homebrew_update_tap__name" "$__homebrew_update_tap__version" "$__homebrew_update_tap__branch"
}

__homebrew__clone() {
  if [ -d "$2/.git" ]; then
    log "updating tap at ${2}"
    git -C "$2" fetch origin
  else
    log "cloning tap from ${1}"
    git clone "$1" "$2"
  fi
}

__homebrew__checkout() {
  git -C "$1" checkout "$2"
  git -C "$1" reset --hard "origin/${2}"
}

__homebrew__configure_identity() {
  git -C "$1" config user.name "$2"
  git -C "$1" config user.email "$3"
}

__homebrew__write_formula() {
  __homebrew__write_formula__formula_dir="${1}/Formula"

  mkdir -p "$__homebrew__write_formula__formula_dir"
  echo "$3" > "${__homebrew__write_formula__formula_dir}/${2}.rb"
  log "wrote Formula/${2}.rb"
}

__homebrew__commit_and_push() {
  __homebrew__commit_and_push__workdir="$1"
  __homebrew__commit_and_push__name="$2"
  __homebrew__commit_and_push__version="$3"
  __homebrew__commit_and_push__branch="$4"

  git -C "$__homebrew__commit_and_push__workdir" add "Formula/${__homebrew__commit_and_push__name}.rb"

  if git -C "$__homebrew__commit_and_push__workdir" diff --cached --quiet; then
    log "no changes to Formula/${__homebrew__commit_and_push__name}.rb"
    return 0
  fi

  git -C "$__homebrew__commit_and_push__workdir" commit -m "${__homebrew__commit_and_push__name} ${__homebrew__commit_and_push__version}"
  git -C "$__homebrew__commit_and_push__workdir" push --force-with-lease origin "$__homebrew__commit_and_push__branch"
  log "pushed ${__homebrew__commit_and_push__name} ${__homebrew__commit_and_push__version} to tap"
}
