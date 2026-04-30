#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/homebrew/api.sh"

  export GIT_AUTHOR_NAME="test"
  export GIT_AUTHOR_EMAIL="test@test"
  export GIT_COMMITTER_NAME="test"
  export GIT_COMMITTER_EMAIL="test@test"
}

# ==========================================================================
# __homebrew__ruby_class_name
# ==========================================================================

@test "ruby_class_name: simple name" {
  run __homebrew__ruby_class_name "insights"
  assert_success
  assert_output "Insights"
}

@test "ruby_class_name: hyphenated name" {
  run __homebrew__ruby_class_name "git-fu"
  assert_success
  assert_output "GitFu"
}

@test "ruby_class_name: underscored name" {
  run __homebrew__ruby_class_name "my_tool" 
  assert_success
  assert_output "MyTool"
}

# ==========================================================================
# __homebrew__sha256_for
# ==========================================================================

@test "sha256_for: computes correct hash" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo -n "test content" > "$tmpdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  local expected
  expected="$(sha256sum "$tmpdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz" | cut -d' ' -f1)"

  run __homebrew__sha256_for "mybin" "1.0.0" "x86_64-apple-darwin" "$tmpdir"
  assert_success
  assert_output "$expected"

  rm -rf "$tmpdir"
}

@test "sha256_for: fails when tarball missing" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  run __homebrew__sha256_for "mybin" "1.0.0" "x86_64-apple-darwin" "$tmpdir"
  assert_failure

  rm -rf "$tmpdir"
}

# ==========================================================================
# homebrew_generate_formula
# ==========================================================================

@test "generate_formula: produces valid formula structure" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo -n "darwin-x86" > "$tmpdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  echo -n "darwin-arm" > "$tmpdir/mybin-1.0.0-aarch64-apple-darwin.tar.gz"
  echo -n "linux-x86" > "$tmpdir/mybin-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  echo -n "linux-arm" > "$tmpdir/mybin-1.0.0-aarch64-unknown-linux-gnu.tar.gz"

  local metadata
  metadata="$(jq_obj \
    '.name' 'mybin' \
    '.version' '1.0.0' \
    '.description' 'A test binary' \
    '.homepage' 'https://example.com' \
    '.license' 'MIT')"

  local result
  result="$(homebrew_generate_formula "$metadata" "https://example.com/releases/v1.0.0" "$tmpdir")"

  [[ "$result" == *"class Mybin < Formula"* ]]
  [[ "$result" == *'desc "A test binary"'* ]]
  [[ "$result" == *'homepage "https://example.com"'* ]]
  [[ "$result" == *'version "1.0.0"'* ]]
  [[ "$result" == *'license "MIT"'* ]]
  [[ "$result" == *"on_macos do"* ]]
  [[ "$result" == *"on_linux do"* ]]
  [[ "$result" == *"Hardware::CPU.arm?"* ]]
  [[ "$result" == *'bin.install "mybin"'* ]]
  [[ "$result" == *"mybin-1.0.0-x86_64-apple-darwin.tar.gz"* ]]
  [[ "$result" == *"mybin-1.0.0-aarch64-apple-darwin.tar.gz"* ]]
  [[ "$result" == *"mybin-1.0.0-x86_64-unknown-linux-gnu.tar.gz"* ]]
  [[ "$result" == *"mybin-1.0.0-aarch64-unknown-linux-gnu.tar.gz"* ]]

  rm -rf "$tmpdir"
}

@test "generate_formula: custom bin name" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo -n "a" > "$tmpdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  echo -n "b" > "$tmpdir/mybin-1.0.0-aarch64-apple-darwin.tar.gz"
  echo -n "c" > "$tmpdir/mybin-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  echo -n "d" > "$tmpdir/mybin-1.0.0-aarch64-unknown-linux-gnu.tar.gz"

  local metadata
  metadata="$(jq_obj \
    '.name' 'mybin' \
    '.version' '1.0.0' \
    '.description' 'Test' \
    '.homepage' 'https://example.com' \
    '.license' 'MIT' \
    '.bin' 'custom-binary')"

  local result
  result="$(homebrew_generate_formula "$metadata" "https://example.com/v1.0.0" "$tmpdir")"

  [[ "$result" == *'bin.install "custom-binary"'* ]]

  rm -rf "$tmpdir"
}

# ==========================================================================
# homebrew_update_tap (local git round-trip)
# ==========================================================================

__test__init_bare_repo() {
  local bare="$1"
  local tmp
  tmp="$(mktemp -d)"

  git init --bare --initial-branch=main "$bare" 2>/dev/null
  git clone "$bare" "$tmp" 2>/dev/null
  git -C "$tmp" checkout -b main 2>/dev/null
  git -C "$tmp" -c user.name="test" -c user.email="test@test" commit --allow-empty -m "init" 2>/dev/null
  git -C "$tmp" push origin main 2>/dev/null
  rm -rf "$tmp"
}

@test "update_tap: creates formula and pushes to bare repo" {
  local bare_repo
  bare_repo="$(mktemp -d)"
  __test__init_bare_repo "$bare_repo"

  local formula_rb='class Test < Formula
  desc "test"
end'

  homebrew_update_tap "$bare_repo" "$formula_rb" "test-tool" "1.0.0"

  local checkout
  checkout="$(mktemp -d)"
  git clone "$bare_repo" "$checkout" 2>/dev/null

  [[ -f "$checkout/Formula/test-tool.rb" ]]

  local commit_msg
  commit_msg="$(git -C "$checkout" log -1 --format='%s')"
  assert_equal "$commit_msg" "test-tool 1.0.0"

  rm -rf "$bare_repo" "$checkout"
}

@test "update_tap: no-op when formula unchanged" {
  local bare_repo
  bare_repo="$(mktemp -d)"
  __test__init_bare_repo "$bare_repo"

  local formula_rb='class Test < Formula
  desc "test"
end'

  homebrew_update_tap "$bare_repo" "$formula_rb" "test-tool" "1.0.0"
  homebrew_update_tap "$bare_repo" "$formula_rb" "test-tool" "1.0.0"

  local checkout
  checkout="$(mktemp -d)"
  git clone "$bare_repo" "$checkout" 2>/dev/null

  local commit_count
  commit_count="$(git -C "$checkout" rev-list --count HEAD)"
  assert_equal "$commit_count" "2"

  rm -rf "$bare_repo" "$checkout"
}

# ==========================================================================
# homebrew_build_metadata
# ==========================================================================

@test "build_metadata: all fields present" {
  local result
  result="$(homebrew_build_metadata "insights" "1.2.0" "Knowledge management" "https://example.com" "MIT" "ins")"

  assert_equal "$(jq_get "$result" '.name')" "insights"
  assert_equal "$(jq_get "$result" '.version')" "1.2.0"
  assert_equal "$(jq_get "$result" '.description')" "Knowledge management"
  assert_equal "$(jq_get "$result" '.homepage')" "https://example.com"
  assert_equal "$(jq_get "$result" '.license')" "MIT"
  assert_equal "$(jq_get "$result" '.bin')" "ins"
}

@test "build_metadata: only required fields" {
  local result
  result="$(homebrew_build_metadata "mybin" "0.1.0")"

  assert_equal "$(jq_get "$result" '.name')" "mybin"
  assert_equal "$(jq_get "$result" '.version')" "0.1.0"
  assert_equal "$(jq_get "$result" '.license')" "MIT"

  local has_desc
  has_desc="$(echo "$result" | jq 'has("description")')"
  assert_equal "$has_desc" "false"
}

@test "build_metadata: omits empty optional fields" {
  local result
  result="$(homebrew_build_metadata "tool" "2.0.0" "" "" "Apache-2.0" "")"

  assert_equal "$(jq_get "$result" '.license')" "Apache-2.0"

  local keys
  keys="$(echo "$result" | jq -r 'keys | join(",")')"
  assert_equal "$keys" "license,name,version"
}

@test "build_metadata: fails when name is empty" {
  run homebrew_build_metadata "" "1.0.0"
  assert_failure
}

@test "build_metadata: fails when version is empty" {
  run homebrew_build_metadata "tool" ""
  assert_failure
}
