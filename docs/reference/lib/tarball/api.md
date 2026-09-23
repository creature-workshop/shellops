# lib/tarball/api.sh (module)

Language-agnostic release artifact packaging.

Produces canonically-named tarballs from files or directories.
Callers handle any pre-packaging steps (stripping, signing, etc.).

## Public functions

### `tarball__validate_artifacts`

Validates an artifacts JSON array: checks schema conformance and verifies
that every listed file path exists on disk.

  tarball__validate_artifacts "$json"
  tarball__validate_artifacts "$(cat artifacts.json)"

### `tarball__save_artifacts_json`

Validates the artifacts JSON array $2 and writes it to <outdir>/artifacts.json,
creating the output directory $1. Prints the validated JSON array to stdout.

  tarball__save_artifacts_json "./dist" "$json"

### `tarball__save_artifacts`

Validates variadic file paths and writes an artifacts.json to the given output
directory. Prints the validated JSON array to stdout.

  tarball__save_artifacts "./dist" path/to/a.tar.gz path/to/b.tar.gz

### `tarball__load_artifacts`

Reads an artifacts JSON file, validates it, and prints each path line-by-line.

  paths="$(tarball__load_artifacts "./dist/artifacts.json")"

### `tarball__artifacts_from`

Prints the paths the artifacts file $1 names as a struct array, and an empty
array when there is no such file: a build with nothing to ship writes none.
A file naming a missing path fails.

  tarball__artifacts_from ./dist/artifacts.json  ->  ["./dist/a.tar.gz"]
  tarball__artifacts_from ./dist/absent.json     ->  []

### `tarball__artifacts_dir`

Prints the directory the artifacts file $1 sits in, where a build's outputs
and their SHA256SUMS belong, and the working directory when no file was
named.

  tarball__artifacts_dir ./dist/artifacts.json  ->  ./dist
  tarball__artifacts_dir ""                     ->  .

### `tarball__write_checksums`

Writes <outdir>/SHA256SUMS for the files the struct array $2 names, one line
per file in sha256sum's own form against the file's base name, so a reader
checks a download where it landed, and prints the path written. A SHA256SUMS
already in the array is left out of its own listing.

  tarball__write_checksums ./dist '["./dist/a.tar.gz"]'  ->  ./dist/SHA256SUMS

### `tarball__with_checksums`

Prints the struct array $2 with the SHA256SUMS written for it in $1 appended;
an empty array stays empty, since there is nothing to sum.

  tarball__with_checksums ./dist '["./dist/a.tar.gz"]'  ->  ["./dist/a.tar.gz","./dist/SHA256SUMS"]

### `tarball__artifact_name`

Returns the canonical artifact filename for a release tarball.

  tarball__artifact_name "insights" "1.2.0" "x86_64-apple-darwin"
  # => insights-1.2.0-x86_64-apple-darwin.tar.gz

  tarball__artifact_name "violet" "0.3.1" "aarch64-unknown-linux-gnu" "tar.xz"
  # => violet-0.3.1-aarch64-unknown-linux-gnu.tar.xz

### `tarball__stage`

Stages a file or directory into the build directory layout expected by
tarball__create_all.

  tarball__stage "/path/to/binary" "$build_dir" "x86_64-apple-darwin"
  tarball__stage "/path/to/dir" "$build_dir" "x86_64-apple-darwin"

### `tarball__stage_all`

Stages a file or directory for every triple in a JSON array. The
source_callback receives each triple as its first argument, followed by any
extra args, and should echo the path to the artifact to stage.

  tarball__stage_all "$build_dir" "$triples" my_source_callback [extra_args...]
  # callback signature: my_source_callback "x86_64-apple-darwin" [extra_args...] -> echoes path

### `tarball__create`

Packages a file or directory into a canonically-named tarball.

The tarball is created in outdir. The archived content is placed
under a top-level directory matching the artifact stem (name-version-triple)
so extraction produces a single predictable folder.

  tarball__create "/path/to/binary" "insights" "1.2.0" "x86_64-apple-darwin" "./dist"

Returns the path to the created tarball.

### `tarball__create_all`

Packages every triple's artifact from a build output directory.

Expects a directory layout where each triple has its own subdirectory
containing the file(s) to package:

  build_output/
    x86_64-apple-darwin/
      mybin
    aarch64-unknown-linux-gnu/
      mybin

  tarball__create_all "./build_output" "mybin" "1.0.0" "./dist"

Creates one tarball per subdirectory. Returns a JSON array of output paths.

## Private functions

- `__tarball__artifact_missing`
- `__tarball__checksum_line`
- `__tarball__stage_one`
- `__tarball__compression_flag`
- `__tarball__human_size`
- `__tarball__fmt_size`

