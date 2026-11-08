#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/tarball/api.sh"
}

@test "artifact_name: default tar.gz format" {
  run tarball__artifact_name "insights" "1.2.0" "x86_64-apple-darwin"
  assert_success
  assert_output "insights-1.2.0-x86_64-apple-darwin.tar.gz"
}

@test "artifact_name: custom format" {
  run tarball__artifact_name "violet" "0.3.1" "aarch64-unknown-linux-gnu" "tar.xz"
  assert_success
  assert_output "violet-0.3.1-aarch64-unknown-linux-gnu.tar.xz"
}

@test "package: creates tarball from a single file" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  echo "binary content" > "$tmpdir/mybin"

  run tarball__create "$tmpdir/mybin" "mybin" "1.0.0" "x86_64-apple-darwin" "$outdir"
  assert_success

  local tarball="$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  [[ -f "$tarball" ]]

  local extract_dir
  extract_dir="$(mktemp -d)"
  tar -xzf "$tarball" -C "$extract_dir"
  [[ -f "$extract_dir/mybin-1.0.0-x86_64-apple-darwin/mybin" ]]

  rm -rf "$tmpdir" "$outdir" "$extract_dir"
}

@test "package: returns the tarball path" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  echo "binary content" > "$tmpdir/mybin"

  run tarball__create "$tmpdir/mybin" "mybin" "1.0.0" "x86_64-apple-darwin" "$outdir"
  assert_success

  local expected="$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  [[ "$output" == *"$expected"* ]]

  rm -rf "$tmpdir" "$outdir"
}

@test "package: creates tarball from a directory" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  mkdir -p "$tmpdir/src"
  echo "bin" > "$tmpdir/src/mybin"
  echo "readme" > "$tmpdir/src/README.md"

  run tarball__create "$tmpdir/src" "mybin" "2.0.0" "aarch64-unknown-linux-gnu" "$outdir"
  assert_success

  local tarball="$outdir/mybin-2.0.0-aarch64-unknown-linux-gnu.tar.gz"
  [[ -f "$tarball" ]]

  local extract_dir
  extract_dir="$(mktemp -d)"
  tar -xzf "$tarball" -C "$extract_dir"
  [[ -f "$extract_dir/mybin-2.0.0-aarch64-unknown-linux-gnu/mybin" ]]
  [[ -f "$extract_dir/mybin-2.0.0-aarch64-unknown-linux-gnu/README.md" ]]

  rm -rf "$tmpdir" "$outdir" "$extract_dir"
}

@test "package_all: packages each triple subdirectory" {
  local build_dir outdir
  build_dir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  mkdir -p "$build_dir/x86_64-apple-darwin"
  echo "bin-darwin" > "$build_dir/x86_64-apple-darwin/mybin"

  mkdir -p "$build_dir/aarch64-unknown-linux-gnu"
  echo "bin-linux" > "$build_dir/aarch64-unknown-linux-gnu/mybin"

  local result
  result="$(tarball__create_all "$build_dir" "mybin" "1.0.0" "$outdir")"

  [[ -f "$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz" ]]
  [[ -f "$outdir/mybin-1.0.0-aarch64-unknown-linux-gnu.tar.gz" ]]

  local count
  @len count "$result"
  assert_equal "$count" "2"

  rm -rf "$build_dir" "$outdir"
}

@test "compression_flag: tar.gz" {
  run __tarball__compression_flag "tar.gz"
  assert_success
  assert_output "-z"
}

@test "compression_flag: tar.xz" {
  run __tarball__compression_flag "tar.xz"
  assert_success
  assert_output "-J"
}

@test "compression_flag: tar.bz2" {
  run __tarball__compression_flag "tar.bz2"
  assert_success
  assert_output "-j"
}

@test "compression_flag: plain tar" {
  run __tarball__compression_flag "tar"
  assert_success
  assert_output ""
}

@test "compression_flag: unsupported format fails" {
  run __tarball__compression_flag "zip"
  assert_failure
}

@test "create: tar.xz format produces valid archive" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  echo "binary content" > "$tmpdir/mybin"

  run tarball__create "$tmpdir/mybin" "mybin" "1.0.0" "x86_64-apple-darwin" "$outdir" "tar.xz"
  assert_success

  local tarball="$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.xz"
  [[ -f "$tarball" ]]

  local extract_dir
  extract_dir="$(mktemp -d)"
  tar -xJf "$tarball" -C "$extract_dir"
  [[ -f "$extract_dir/mybin-1.0.0-x86_64-apple-darwin/mybin" ]]

  rm -rf "$tmpdir" "$outdir" "$extract_dir"
}

@test "create_all: empty build dir returns empty array" {
  local build_dir outdir
  build_dir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  local result
  result="$(tarball__create_all "$build_dir" "mybin" "1.0.0" "$outdir")"

  assert_equal "$(json_of "$result")" "[]"

  rm -rf "$build_dir" "$outdir"
}

@test "human_size: bytes" {
  local tmpfile
  tmpfile="$(mktemp)"
  echo -n "hi" > "$tmpfile"

  run __tarball__human_size "$tmpfile"
  assert_success
  assert_output "2B"

  rm -f "$tmpfile"
}

@test "human_size: kilobytes" {
  local tmpfile
  tmpfile="$(mktemp)"
  dd if=/dev/zero of="$tmpfile" bs=1024 count=5 2>/dev/null

  run __tarball__human_size "$tmpfile"
  assert_success
  assert_output "5.0K"

  rm -f "$tmpfile"
}

@test "stage: copies file into triple subdirectory" {
  local build_dir source_dir
  build_dir="$(mktemp -d)"
  source_dir="$(mktemp -d)"

  echo "binary" > "$source_dir/mybin"

  tarball__stage "$source_dir/mybin" "$build_dir" "x86_64-apple-darwin"

  [[ -f "$build_dir/x86_64-apple-darwin/mybin" ]]
  [[ "$(cat "$build_dir/x86_64-apple-darwin/mybin")" == "binary" ]]

  rm -rf "$build_dir" "$source_dir"
}

@test "stage: creates triple directory if missing" {
  local build_dir source_dir
  build_dir="$(mktemp -d)"
  source_dir="$(mktemp -d)"

  echo "bin" > "$source_dir/mybin"

  [[ ! -d "$build_dir/aarch64-unknown-linux-gnu" ]]
  tarball__stage "$source_dir/mybin" "$build_dir" "aarch64-unknown-linux-gnu"
  [[ -d "$build_dir/aarch64-unknown-linux-gnu" ]]

  rm -rf "$build_dir" "$source_dir"
}

@test "stage: copies directory recursively" {
  local build_dir source_dir
  build_dir="$(mktemp -d)"
  source_dir="$(mktemp -d)"

  mkdir -p "$source_dir/pkg/sub"
  echo "bin" > "$source_dir/pkg/mybin"
  echo "readme" > "$source_dir/pkg/sub/README.md"

  tarball__stage "$source_dir/pkg" "$build_dir" "x86_64-apple-darwin"

  [[ -d "$build_dir/x86_64-apple-darwin/pkg" ]]
  [[ -f "$build_dir/x86_64-apple-darwin/pkg/mybin" ]]
  [[ -f "$build_dir/x86_64-apple-darwin/pkg/sub/README.md" ]]

  rm -rf "$build_dir" "$source_dir"
}

@test "stage_all: stages files for each triple via callback" {
  local build_dir source_dir
  build_dir="$(mktemp -d)"
  source_dir="$(mktemp -d)"

  mkdir -p "$source_dir/x86_64-apple-darwin" "$source_dir/aarch64-unknown-linux-gnu"
  echo "darwin-bin" > "$source_dir/x86_64-apple-darwin/mybin"
  echo "linux-bin" > "$source_dir/aarch64-unknown-linux-gnu/mybin"

  __test_source_callback() {
    local triple="$1" base="$2"
    echo "${base}/${triple}/mybin"
  }

  local triples='["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'

  tarball__stage_all "$build_dir" "$triples" __test_source_callback "$source_dir"

  [[ -f "$build_dir/x86_64-apple-darwin/mybin" ]]
  [[ -f "$build_dir/aarch64-unknown-linux-gnu/mybin" ]]
  [[ "$(cat "$build_dir/x86_64-apple-darwin/mybin")" == "darwin-bin" ]]
  [[ "$(cat "$build_dir/aarch64-unknown-linux-gnu/mybin")" == "linux-bin" ]]

  rm -rf "$build_dir" "$source_dir"
}

@test "validate_artifacts: valid array of existing files passes" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo "bin1" > "$tmpdir/a.tar.gz"
  echo "bin2" > "$tmpdir/b.tar.gz"

  local json
  json="$(jq -n --arg a "$tmpdir/a.tar.gz" --arg b "$tmpdir/b.tar.gz" '[$a, $b]')"

  run tarball__validate_artifacts "$json"
  assert_success

  rm -rf "$tmpdir"
}

@test "validate_artifacts: single-element array passes" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo "bin" > "$tmpdir/only.tar.gz"

  local json
  json="$(jq -n --arg f "$tmpdir/only.tar.gz" '[$f]')"

  run tarball__validate_artifacts "$json"
  assert_success

  rm -rf "$tmpdir"
}

@test "validate_artifacts: empty array fails schema" {
  run tarball__validate_artifacts "[]"
  assert_failure
}

@test "validate_artifacts: non-array input fails schema" {
  run tarball__validate_artifacts '"just-a-string"'
  assert_failure
}

@test "validate_artifacts: array with empty string fails schema" {
  run tarball__validate_artifacts '[""]'
  assert_failure
}

@test "validate_artifacts: missing file fails" {
  run tarball__validate_artifacts '["/tmp/does-not-exist-ever.tar.gz"]'
  assert_failure
  assert_output --partial "artifact not found"
}

@test "validate_artifacts: one missing file in batch fails" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo "bin" > "$tmpdir/exists.tar.gz"

  local json
  json="$(jq -n --arg a "$tmpdir/exists.tar.gz" '[$a, "/tmp/nope-missing.tar.gz"]')"

  run tarball__validate_artifacts "$json"
  assert_failure
  assert_output --partial "artifact not found"

  rm -rf "$tmpdir"
}

@test "validate_artifacts: directory paths pass" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  mkdir -p "$tmpdir/subdir"
  echo "file" > "$tmpdir/subdir/readme.md"

  local json
  json="$(jq -n --arg d "$tmpdir/subdir" '[$d]')"

  run tarball__validate_artifacts "$json"
  assert_success

  rm -rf "$tmpdir"
}

@test "validate_artifacts: mix of files and directories passes" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo "bin" > "$tmpdir/a.tar.gz"
  mkdir -p "$tmpdir/extras"

  local json
  json="$(jq -n --arg f "$tmpdir/a.tar.gz" --arg d "$tmpdir/extras" '[$f, $d]')"

  run tarball__validate_artifacts "$json"
  assert_success

  rm -rf "$tmpdir"
}

@test "validate_artifacts: non-json input fails" {
  run tarball__validate_artifacts "not json at all"
  assert_failure
}

@test "save_artifacts: writes artifacts.json and prints json" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  echo "bin1" > "$tmpdir/a.tar.gz"
  echo "bin2" > "$tmpdir/b.tar.gz"

  run tarball__save_artifacts "$outdir" "$tmpdir/a.tar.gz" "$tmpdir/b.tar.gz"
  assert_success

  [[ -f "$outdir/artifacts.json" ]]

  local saved
  saved="$(<"$outdir/artifacts.json")"
  local count
  count="$(echo "$saved" | jq length)"
  assert_equal "$count" "2"

  rm -rf "$tmpdir" "$outdir"
}

@test "save_artifacts: fails with no paths" {
  local outdir
  outdir="$(mktemp -d)"

  run tarball__save_artifacts "$outdir"
  assert_failure
  assert_output --partial "no artifact paths provided"

  rm -rf "$outdir"
}

@test "save_artifacts: fails when a path doesn't exist" {
  local outdir
  outdir="$(mktemp -d)"

  run tarball__save_artifacts "$outdir" "/tmp/nope-not-here.tar.gz"
  assert_failure
  assert_output --partial "artifact not found"

  rm -rf "$outdir"
}

@test "save_artifacts: creates outdir if missing" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$tmpdir/nested/output"

  echo "bin" > "$tmpdir/a.tar.gz"

  run tarball__save_artifacts "$outdir" "$tmpdir/a.tar.gz"
  assert_success
  [[ -f "$outdir/artifacts.json" ]]

  rm -rf "$tmpdir"
}

@test "load_artifacts: reads and prints paths from valid file" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo "bin1" > "$tmpdir/a.tar.gz"
  echo "bin2" > "$tmpdir/b.tar.gz"

  jq -n --arg a "$tmpdir/a.tar.gz" --arg b "$tmpdir/b.tar.gz" '[$a, $b]' > "$tmpdir/artifacts.json"

  run tarball__load_artifacts "$tmpdir/artifacts.json"
  assert_success
  assert_line --index 0 "$tmpdir/a.tar.gz"
  assert_line --index 1 "$tmpdir/b.tar.gz"

  rm -rf "$tmpdir"
}

@test "load_artifacts: fails when file does not exist" {
  run tarball__load_artifacts "/tmp/no-such-artifacts-file.json"
  assert_failure
  assert_output --partial "artifacts file not found"
}

@test "load_artifacts: fails when file contains invalid json" {
  local tmpfile
  tmpfile="$(mktemp)"
  echo "not json" > "$tmpfile"

  run tarball__load_artifacts "$tmpfile"
  assert_failure

  rm -f "$tmpfile"
}

@test "load_artifacts: fails when listed paths don't exist" {
  local tmpfile
  tmpfile="$(mktemp)"
  echo '["/tmp/nope-missing-artifact.tar.gz"]' > "$tmpfile"

  run tarball__load_artifacts "$tmpfile"
  assert_failure
  assert_output --partial "artifact not found"

  rm -f "$tmpfile"
}

@test "stage_all: passes extra args through to callback" {
  local build_dir source_dir
  build_dir="$(mktemp -d)"
  source_dir="$(mktemp -d)"

  echo "content" > "$source_dir/custom"

  __test_extra_args_callback() {
    local triple="$1" dir="$2" name="$3"
    echo "${dir}/${name}"
  }

  local triples='["x86_64-apple-darwin"]'

  tarball__stage_all "$build_dir" "$triples" __test_extra_args_callback "$source_dir" "custom"

  [[ -f "$build_dir/x86_64-apple-darwin/custom" ]]

  rm -rf "$build_dir" "$source_dir"
}

@test "write_checksums: lists each file's sum against its base name and prints the path" {
  local outdir
  outdir="$(mktemp -d)"
  mkdir -p "$outdir/a" "$outdir/b"
  echo one > "$outdir/a/one.tar.gz"
  echo two > "$outdir/b/two.tar.gz"

  @arr at1 "$outdir/a/one.tar.gz" "$outdir/b/two.tar.gz"
  run tarball__write_checksums "$outdir" "$at1"
  assert_success
  assert_output "$outdir/SHA256SUMS"
  assert_equal "$(cat "$outdir/SHA256SUMS")" "$(sha256sum "$outdir/a/one.tar.gz" | cut -d' ' -f1)  one.tar.gz
$(sha256sum "$outdir/b/two.tar.gz" | cut -d' ' -f1)  two.tar.gz"

  rm -rf "$outdir"
}

@test "write_checksums: leaves a SHA256SUMS already in the list out of its own listing" {
  local outdir
  outdir="$(mktemp -d)"
  echo one > "$outdir/one.tar.gz"
  echo stale > "$outdir/SHA256SUMS"

  @arr at2 "$outdir/one.tar.gz" "$outdir/SHA256SUMS"
  run tarball__write_checksums "$outdir" "$at2"
  assert_success
  [ "$(wc -l < "$outdir/SHA256SUMS")" -eq 1 ]
  grep -q '  one.tar.gz$' "$outdir/SHA256SUMS"

  rm -rf "$outdir"
}

@test "with_checksums: appends the SHA256SUMS it wrote, and leaves an empty list empty" {
  local outdir
  outdir="$(mktemp -d)"
  echo one > "$outdir/one.tar.gz"

  @arr at3 "$outdir/one.tar.gz"
  run tarball__with_checksums "$outdir" "$at3"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" "[\"$outdir/one.tar.gz\",\"$outdir/SHA256SUMS\"]"
  [ -f "$outdir/SHA256SUMS" ]

  @arr at4
  run tarball__with_checksums "$outdir/none" "$at4"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" "[]"
  [ ! -e "$outdir/none" ]

  rm -rf "$outdir"
}

@test "artifacts_from: the file's paths as an array, an absent file as none, a missing path as a failure" {
  local outdir
  outdir="$(mktemp -d)"
  echo one > "$outdir/one.tar.gz"
  tarball__save_artifacts "$outdir" "$outdir/one.tar.gz" > /dev/null

  run tarball__artifacts_from "$outdir/artifacts.json"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" "[\"$outdir/one.tar.gz\"]"

  run tarball__artifacts_from "$outdir/absent.json"
  assert_success
  assert_equal "$(jq -c . <<< "$output")" "[]"

  echo "[\"$outdir/gone.tar.gz\"]" > "$outdir/artifacts.json"
  run tarball__artifacts_from "$outdir/artifacts.json"
  assert_failure

  rm -rf "$outdir"
}

@test "artifacts_dir: the file's directory, or the working directory when no file was named" {
  run tarball__artifacts_dir ./dist/artifacts.json
  assert_success
  assert_output "./dist"

  run tarball__artifacts_dir ""
  assert_success
  assert_output "."
}
