#!/usr/bin/env bash

: <<'DOC'
Language-agnostic release artifact packaging.

Produces canonically-named tarballs from files or directories.
Callers handle any pre-packaging steps (stripping, signing, etc.).
DOC

TARBALL_DEFAULT_FORMAT="tar.gz"

: <<'DOC'
Returns the canonical artifact filename for a release tarball.

  tarball_artifact_name "insights" "1.2.0" "x86_64-apple-darwin"
  # => insights-1.2.0-x86_64-apple-darwin.tar.gz

  tarball_artifact_name "violet" "0.3.1" "aarch64-unknown-linux-gnu" "tar.xz"
  # => violet-0.3.1-aarch64-unknown-linux-gnu.tar.xz
DOC
function tarball_artifact_name() {
  local name="$1" version="$2" triple="$3"
  local format="${4:-$TARBALL_DEFAULT_FORMAT}"
  echo "${name}-${version}-${triple}.${format}"
}

: <<'DOC'
Packages a file or directory into a canonically-named tarball.

The tarball is created in outdir. The archived content is placed
under a top-level directory matching the artifact stem (name-version-triple)
so extraction produces a single predictable folder.

  tarball_create "/path/to/binary" "insights" "1.2.0" "x86_64-apple-darwin" "./dist"

Returns the path to the created tarball.
DOC
function tarball_create() {
  local source="$1" name="$2" version="$3" triple="$4" outdir="$5"
  local format="${6:-$TARBALL_DEFAULT_FORMAT}"

  local artifact_name stem
  artifact_name="$(tarball_artifact_name "$name" "$version" "$triple" "$format")"
  stem="${artifact_name%."${format}"}"

  local staging
  staging="$(mktemp -d)"
  mkdir -p "${staging}/${stem}"

  if [[ -d "$source" ]]; then
    cp -r "$source"/. "${staging}/${stem}/"
  else
    cp "$source" "${staging}/${stem}/"
  fi

  mkdir -p "$outdir"

  local -a tar_cmd=(tar -C "$staging")
  local tar_flag
  tar_flag="$(__tarball__compression_flag "$format")"
  [[ -n "$tar_flag" ]] && tar_cmd+=("$tar_flag")
  tar_cmd+=(-cf "${outdir}/${artifact_name}" "$stem")
  "${tar_cmd[@]}"

  rm -rf "$staging"

  local dest="${outdir}/${artifact_name}"
  local size
  size="$(__tarball__human_size "$dest")"
  log "packaged ${dest} (${size})"
  echo "$dest"
}

function __tarball__compression_flag() {
  local format="$1"
  case "$format" in
    tar.gz)  echo "-z" ;;
    tar.xz)  echo "-J" ;;
    tar.bz2) echo "-j" ;;
    tar)     echo "" ;;
    *)
      error "tarball: unsupported format '$format'"
      return 1
      ;;
  esac
}

: <<'DOC'
Packages every triple's artifact from a build output directory.

Expects a directory layout where each triple has its own subdirectory
containing the file(s) to package:

  build_output/
    x86_64-apple-darwin/
      mybin
    aarch64-unknown-linux-gnu/
      mybin

  tarball_create_all "./build_output" "mybin" "1.0.0" "./dist"

Creates one tarball per subdirectory. Returns a JSON array of output paths.
DOC
function tarball_create_all() {
  local build_dir="$1" name="$2" version="$3" outdir="$4"
  local format="${5:-$TARBALL_DEFAULT_FORMAT}"

  local results="[]"

  for triple_dir in "$build_dir"/*/; do
    [[ -d "$triple_dir" ]] || continue

    local triple
    triple="$(basename "$triple_dir")"

    local dest
    dest="$(tarball_create "$triple_dir" "$name" "$version" "$triple" "$outdir" "$format")"
    results="$(jq_push "$results" '.' "$(jq_wrap "$dest")")"
  done

  echo "$results"
}

function __tarball__human_size() {
  local file="$1"
  local bytes_per_kb=1024
  local bytes_per_mb=$(( 1024 * 1024 ))
  local bytes_per_gb=$(( 1024 * 1024 * 1024 ))

  local bytes
  bytes="$(stat --printf='%s' "$file" 2>/dev/null || stat -f '%z' "$file" 2>/dev/null)"

  if (( bytes >= bytes_per_gb )); then
    __tarball__fmt_size "$bytes" "$bytes_per_gb" "G"
  elif (( bytes >= bytes_per_mb )); then
    __tarball__fmt_size "$bytes" "$bytes_per_mb" "M"
  elif (( bytes >= bytes_per_kb )); then
    __tarball__fmt_size "$bytes" "$bytes_per_kb" "K"
  else
    echo "${bytes}B"
  fi
}

function __tarball__fmt_size() {
  local bytes="$1" divisor="$2" suffix="$3"
  local whole=$(( bytes / divisor ))
  local remainder=$(( (bytes % divisor) * 10 / divisor ))
  echo "${whole}.${remainder}${suffix}"
}
