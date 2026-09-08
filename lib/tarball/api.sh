#!/bin/sh

: <<'DOC'
Language-agnostic release artifact packaging.

Produces canonically-named tarballs from files or directories.
Callers handle any pre-packaging steps (stripping, signing, etc.).
DOC

TARBALL_DEFAULT_FORMAT="tar.gz"
TARBALL_ARTIFACTS_SCHEMA="${SHELLOPS_DIR}/lib/tarball/artifacts.schema.json"

: <<'DOC'
Validates an artifacts JSON array: checks schema conformance and verifies
that every listed file path exists on disk.

  tarball_validate_artifacts "$json"
  tarball_validate_artifacts "$(cat artifacts.json)"
DOC
tarball_validate_artifacts() {
  if ! @validate "$1" "$TARBALL_ARTIFACTS_SCHEMA"; then
    return 1
  fi

  __tarball_validate_artifacts__missing="$(@find __tarball__artifact_missing "$1")"
  if @defined "$__tarball_validate_artifacts__missing"; then
    error "artifact not found: $(@unwrap "$__tarball_validate_artifacts__missing")"
    return 1
  fi
}

__tarball__artifact_missing() {
  __tarball__artifact_missing__path="$(@unwrap "$1")"
  [ ! -f "$__tarball__artifact_missing__path" ] && [ ! -d "$__tarball__artifact_missing__path" ]
}

: <<'DOC'
Validates the artifacts JSON array $2 and writes it to <outdir>/artifacts.json,
creating the output directory $1. Prints the validated JSON array to stdout.

  tarball_save_artifacts_json "./dist" "$json"
DOC
tarball_save_artifacts_json() {
  __tarball_save_artifacts_json__outdir="$1"
  __tarball_save_artifacts_json__json="$2"

  if ! tarball_validate_artifacts "$__tarball_save_artifacts_json__json"; then
    return 1
  fi

  mkdir -p "$__tarball_save_artifacts_json__outdir"
  echo "$__tarball_save_artifacts_json__json" | tee "${__tarball_save_artifacts_json__outdir}/artifacts.json"
}

: <<'DOC'
Validates variadic file paths and writes an artifacts.json to the given output
directory. Prints the validated JSON array to stdout.

  tarball_save_artifacts "./dist" path/to/a.tar.gz path/to/b.tar.gz
DOC
tarball_save_artifacts() {
  __tarball_save_artifacts__outdir="$1"
  shift

  if [ $# -eq 0 ]; then
    error "no artifact paths provided"
    return 1
  fi

  tarball_save_artifacts_json "$__tarball_save_artifacts__outdir" "$(@arr "$@")"
}

: <<'DOC'
Reads an artifacts JSON file, validates it, and prints each path line-by-line.

  paths="$(tarball_load_artifacts "./dist/artifacts.json")"
DOC
tarball_load_artifacts() {
  if [ ! -f "$1" ]; then
    error "artifacts file not found: $1"
    return 1
  fi

  __tarball_load_artifacts__json="$(cat "$1")"

  if ! tarball_validate_artifacts "$__tarball_load_artifacts__json"; then
    error "invalid artifacts file: $1"
    return 1
  fi

  @get "$__tarball_load_artifacts__json" '.[]'
}

: <<'DOC'
Returns the canonical artifact filename for a release tarball.

  tarball_artifact_name "insights" "1.2.0" "x86_64-apple-darwin"
  # => insights-1.2.0-x86_64-apple-darwin.tar.gz

  tarball_artifact_name "violet" "0.3.1" "aarch64-unknown-linux-gnu" "tar.xz"
  # => violet-0.3.1-aarch64-unknown-linux-gnu.tar.xz
DOC
tarball_artifact_name() {
  echo "${1}-${2}-${3}.${4:-$TARBALL_DEFAULT_FORMAT}"
}

: <<'DOC'
Stages a file or directory into the build directory layout expected by
tarball_create_all.

  tarball_stage "/path/to/binary" "$build_dir" "x86_64-apple-darwin"
  tarball_stage "/path/to/dir" "$build_dir" "x86_64-apple-darwin"
DOC
tarball_stage() {
  mkdir -p "${2}/${3}"

  if [ -d "$1" ]; then
    cp -r "$1" "${2}/${3}/"
  else
    cp "$1" "${2}/${3}/"
  fi
}

: <<'DOC'
Stages a file or directory for every triple in a JSON array. The
source_callback receives each triple as its first argument, followed by any
extra args, and should echo the path to the artifact to stage.

  tarball_stage_all "$build_dir" "$triples" my_source_callback [extra_args...]
  # callback signature: my_source_callback "x86_64-apple-darwin" [extra_args...] -> echoes path
DOC
tarball_stage_all() {
  __tarball_stage_all__build_dir="$1"
  __tarball_stage_all__triples="$2"
  __tarball_stage_all__source_callback="$3"
  shift 3
  @foreach __tarball__stage_one "$__tarball_stage_all__triples" "$__tarball_stage_all__build_dir" "$__tarball_stage_all__source_callback" "$@"
}

__tarball__stage_one() {
  __tarball__stage_one__triple="$(@unwrap "$1")"
  __tarball__stage_one__build_dir="$2"
  __tarball__stage_one__source_callback="$3"
  shift 3
  __tarball__stage_one__source="$("$__tarball__stage_one__source_callback" "$__tarball__stage_one__triple" "$@")"
  tarball_stage "$__tarball__stage_one__source" "$__tarball__stage_one__build_dir" "$__tarball__stage_one__triple"
}

: <<'DOC'
Packages a file or directory into a canonically-named tarball.

The tarball is created in outdir. The archived content is placed
under a top-level directory matching the artifact stem (name-version-triple)
so extraction produces a single predictable folder.

  tarball_create "/path/to/binary" "insights" "1.2.0" "x86_64-apple-darwin" "./dist"

Returns the path to the created tarball.
DOC
tarball_create() {
  __tarball_create__source="$1"
  __tarball_create__name="$2"
  __tarball_create__version="$3"
  __tarball_create__triple="$4"
  __tarball_create__outdir="$5"
  __tarball_create__format="${6:-$TARBALL_DEFAULT_FORMAT}"

  __tarball_create__artifact_name="$(tarball_artifact_name "$__tarball_create__name" "$__tarball_create__version" "$__tarball_create__triple" "$__tarball_create__format")"
  __tarball_create__stem="${__tarball_create__artifact_name%."${__tarball_create__format}"}"

  __tarball_create__staging="$(mktemp -d)"
  mkdir -p "${__tarball_create__staging}/${__tarball_create__stem}"

  if [ -d "$__tarball_create__source" ]; then
    cp -r "$__tarball_create__source"/. "${__tarball_create__staging}/${__tarball_create__stem}/"
  else
    cp "$__tarball_create__source" "${__tarball_create__staging}/${__tarball_create__stem}/"
  fi

  mkdir -p "$__tarball_create__outdir"

  __tarball_create__tar_flag="$(__tarball__compression_flag "$__tarball_create__format")"

  # The tar argv is built in the positional parameters (POSIX sh has no
  # arrays).
  set -- tar -C "$__tarball_create__staging"
  [ -n "$__tarball_create__tar_flag" ] && set -- "$@" "$__tarball_create__tar_flag"
  set -- "$@" -cf "${__tarball_create__outdir}/${__tarball_create__artifact_name}" "$__tarball_create__stem"
  "$@"

  rm -rf "$__tarball_create__staging"

  __tarball_create__dest="${__tarball_create__outdir}/${__tarball_create__artifact_name}"
  __tarball_create__size="$(__tarball__human_size "$__tarball_create__dest")"
  log "packaged ${__tarball_create__dest} (${__tarball_create__size})"
  echo "$__tarball_create__dest"
}

__tarball__compression_flag() {
  case "$1" in
    tar.gz)  echo "-z" ;;
    tar.xz)  echo "-J" ;;
    tar.bz2) echo "-j" ;;
    tar)     echo "" ;;
    *)
      error "tarball: unsupported format '$1'"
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
tarball_create_all() {
  __tarball_create_all__build_dir="$1"
  __tarball_create_all__name="$2"
  __tarball_create_all__version="$3"
  __tarball_create_all__outdir="$4"
  __tarball_create_all__format="${5:-$TARBALL_DEFAULT_FORMAT}"

  __tarball_create_all__results="$(@arr)"

  for __tarball_create_all__triple_dir in "$__tarball_create_all__build_dir"/*/; do
    [ -d "$__tarball_create_all__triple_dir" ] || continue

    __tarball_create_all__triple="$(basename "$__tarball_create_all__triple_dir")"

    __tarball_create_all__dest="$(tarball_create "$__tarball_create_all__triple_dir" "$__tarball_create_all__name" "$__tarball_create_all__version" "$__tarball_create_all__triple" "$__tarball_create_all__outdir" "$__tarball_create_all__format")"
    __tarball_create_all__results="$(@push "$__tarball_create_all__results" '.' "$(@wrap "$__tarball_create_all__dest")")"
  done

  echo "$__tarball_create_all__results"
}

__tarball__human_size() {
  __tarball__human_size__bytes_per_kb=1024
  __tarball__human_size__bytes_per_mb=$(( 1024 * 1024 ))
  __tarball__human_size__bytes_per_gb=$(( 1024 * 1024 * 1024 ))

  if [ ! -f "$1" ]; then
    error "not a file: $1"
    return 1
  fi

  __tarball__human_size__bytes="$(stat --printf='%s' "$1" 2>/dev/null || stat -f '%z' "$1" 2>/dev/null)"

  if [ "$__tarball__human_size__bytes" -ge "$__tarball__human_size__bytes_per_gb" ]; then
    __tarball__fmt_size "$__tarball__human_size__bytes" "$__tarball__human_size__bytes_per_gb" "G"
  elif [ "$__tarball__human_size__bytes" -ge "$__tarball__human_size__bytes_per_mb" ]; then
    __tarball__fmt_size "$__tarball__human_size__bytes" "$__tarball__human_size__bytes_per_mb" "M"
  elif [ "$__tarball__human_size__bytes" -ge "$__tarball__human_size__bytes_per_kb" ]; then
    __tarball__fmt_size "$__tarball__human_size__bytes" "$__tarball__human_size__bytes_per_kb" "K"
  else
    echo "${__tarball__human_size__bytes}B"
  fi
}

__tarball__fmt_size() {
  __tarball__fmt_size__whole=$(( $1 / $2 ))
  __tarball__fmt_size__remainder=$(( ($1 % $2) * 10 / $2 ))
  echo "${__tarball__fmt_size__whole}.${__tarball__fmt_size__remainder}${3}"
}
