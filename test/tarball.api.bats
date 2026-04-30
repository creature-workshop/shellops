#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/tarball/api.sh"
}

# ==========================================================================
# tarball_artifact_name
# ==========================================================================

@test "artifact_name: default tar.gz format" {
  run tarball_artifact_name "insights" "1.2.0" "x86_64-apple-darwin"
  assert_success
  assert_output "insights-1.2.0-x86_64-apple-darwin.tar.gz"
}

@test "artifact_name: custom format" {
  run tarball_artifact_name "violet" "0.3.1" "aarch64-unknown-linux-gnu" "tar.xz"
  assert_success
  assert_output "violet-0.3.1-aarch64-unknown-linux-gnu.tar.xz"
}

# ==========================================================================
# tarball_create: single file
# ==========================================================================

@test "package: creates tarball from a single file" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  echo "binary content" > "$tmpdir/mybin"

  run tarball_create "$tmpdir/mybin" "mybin" "1.0.0" "x86_64-apple-darwin" "$outdir"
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

  run tarball_create "$tmpdir/mybin" "mybin" "1.0.0" "x86_64-apple-darwin" "$outdir"
  assert_success

  local expected="$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  [[ "$output" == *"$expected"* ]]

  rm -rf "$tmpdir" "$outdir"
}

# ==========================================================================
# tarball_create: directory
# ==========================================================================

@test "package: creates tarball from a directory" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  mkdir -p "$tmpdir/src"
  echo "bin" > "$tmpdir/src/mybin"
  echo "readme" > "$tmpdir/src/README.md"

  run tarball_create "$tmpdir/src" "mybin" "2.0.0" "aarch64-unknown-linux-gnu" "$outdir"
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

# ==========================================================================
# tarball_create_all
# ==========================================================================

@test "package_all: packages each triple subdirectory" {
  local build_dir outdir
  build_dir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  mkdir -p "$build_dir/x86_64-apple-darwin"
  echo "bin-darwin" > "$build_dir/x86_64-apple-darwin/mybin"

  mkdir -p "$build_dir/aarch64-unknown-linux-gnu"
  echo "bin-linux" > "$build_dir/aarch64-unknown-linux-gnu/mybin"

  local result
  result="$(tarball_create_all "$build_dir" "mybin" "1.0.0" "$outdir")"

  [[ -f "$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz" ]]
  [[ -f "$outdir/mybin-1.0.0-aarch64-unknown-linux-gnu.tar.gz" ]]

  local count
  count="$(jq_len "$result")"
  assert_equal "$count" "2"

  rm -rf "$build_dir" "$outdir"
}

# ==========================================================================
# __tarball__compression_flag
# ==========================================================================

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

# ==========================================================================
# tarball_create: tar.xz format
# ==========================================================================

@test "create: tar.xz format produces valid archive" {
  local tmpdir outdir
  tmpdir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  echo "binary content" > "$tmpdir/mybin"

  run tarball_create "$tmpdir/mybin" "mybin" "1.0.0" "x86_64-apple-darwin" "$outdir" "tar.xz"
  assert_success

  local tarball="$outdir/mybin-1.0.0-x86_64-apple-darwin.tar.xz"
  [[ -f "$tarball" ]]

  local extract_dir
  extract_dir="$(mktemp -d)"
  tar -xJf "$tarball" -C "$extract_dir"
  [[ -f "$extract_dir/mybin-1.0.0-x86_64-apple-darwin/mybin" ]]

  rm -rf "$tmpdir" "$outdir" "$extract_dir"
}

# ==========================================================================
# tarball_create_all: empty build dir
# ==========================================================================

@test "create_all: empty build dir returns empty array" {
  local build_dir outdir
  build_dir="$(mktemp -d)"
  outdir="$(mktemp -d)"

  local result
  result="$(tarball_create_all "$build_dir" "mybin" "1.0.0" "$outdir")"

  assert_equal "$result" "[]"

  rm -rf "$build_dir" "$outdir"
}

# ==========================================================================
# __tarball__human_size
# ==========================================================================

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

# ==========================================================================
# tarball_stage
# ==========================================================================

@test "stage: copies file into triple subdirectory" {
  local build_dir source_dir
  build_dir="$(mktemp -d)"
  source_dir="$(mktemp -d)"

  echo "binary" > "$source_dir/mybin"

  tarball_stage "$source_dir/mybin" "$build_dir" "x86_64-apple-darwin"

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
  tarball_stage "$source_dir/mybin" "$build_dir" "aarch64-unknown-linux-gnu"
  [[ -d "$build_dir/aarch64-unknown-linux-gnu" ]]

  rm -rf "$build_dir" "$source_dir"
}

# ==========================================================================
# tarball_stage_all
# ==========================================================================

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

  tarball_stage_all "$build_dir" "$triples" __test_source_callback "$source_dir"

  [[ -f "$build_dir/x86_64-apple-darwin/mybin" ]]
  [[ -f "$build_dir/aarch64-unknown-linux-gnu/mybin" ]]
  [[ "$(cat "$build_dir/x86_64-apple-darwin/mybin")" == "darwin-bin" ]]
  [[ "$(cat "$build_dir/aarch64-unknown-linux-gnu/mybin")" == "linux-bin" ]]

  rm -rf "$build_dir" "$source_dir"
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

  tarball_stage_all "$build_dir" "$triples" __test_extra_args_callback "$source_dir" "custom"

  [[ -f "$build_dir/x86_64-apple-darwin/custom" ]]

  rm -rf "$build_dir" "$source_dir"
}
