#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/homebrew/api.sh"

  export GIT_AUTHOR_NAME="test"
  export GIT_AUTHOR_EMAIL="test@test"
  export GIT_COMMITTER_NAME="test"
  export GIT_COMMITTER_EMAIL="test@test"
}

@test "new_formula_metadata: the command-name for the formula, its binary and its tarballs, and the manifest's description and repository" {
  export PROJ="$BATS_TEST_TMPDIR"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$PROJ/manifest.json" .org '"ksoft"' .repo '"tool"' '."command-name"' '"tool"' .description '"A tool"'

  run homebrew__new_formula_metadata
  assert_success
  @get name "$output" '.name'
  assert_equal "$name" tool
  @get bin "$output" '.bin'
  assert_equal "$bin" tool
  @get artifact "$output" '.artifact'
  assert_equal "$artifact" tool
  @get version "$output" '.version'
  assert_equal "$version" ""
  @get description "$output" '.description'
  assert_equal "$description" "A tool"
  @get homepage "$output" '.homepage'
  assert_equal "$homepage" https://github.com/ksoft/tool
  @get license "$output" '.license'
  assert_equal "$license" MIT
}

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

@test "generate_formula: produces valid formula structure" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo -n "darwin-x86" > "$tmpdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"
  echo -n "darwin-arm" > "$tmpdir/mybin-1.0.0-aarch64-apple-darwin.tar.gz"
  echo -n "linux-x86" > "$tmpdir/mybin-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  echo -n "linux-arm" > "$tmpdir/mybin-1.0.0-aarch64-unknown-linux-gnu.tar.gz"

  local metadata
  @obj metadata \
    '.name' 'mybin' \
    '.version' '1.0.0' \
    '.description' 'A test binary' \
    '.homepage' 'https://example.com' \
    '.license' 'MIT'

  local result
  result="$(homebrew__generate_formula "$metadata" "https://example.com/releases/v1.0.0" "$tmpdir")"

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
  @obj metadata \
    '.name' 'mybin' \
    '.version' '1.0.0' \
    '.description' 'Test' \
    '.homepage' 'https://example.com' \
    '.license' 'MIT' \
    '.bin' 'custom-binary'

  local result
  result="$(homebrew__generate_formula "$metadata" "https://example.com/v1.0.0" "$tmpdir")"

  [[ "$result" == *'bin.install "custom-binary"'* ]]

  rm -rf "$tmpdir"
}

@test "generate_formula: tarballs named apart from the formula are linked and summed by their own name" {
  local tmpdir
  tmpdir="$(mktemp -d)"

  echo -n "a" > "$tmpdir/cli-1.0.0-x86_64-apple-darwin.tar.gz"
  echo -n "b" > "$tmpdir/cli-1.0.0-aarch64-apple-darwin.tar.gz"
  echo -n "c" > "$tmpdir/cli-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  echo -n "d" > "$tmpdir/cli-1.0.0-aarch64-unknown-linux-gnu.tar.gz"

  local metadata
  @obj metadata \
    '.name' 'mybin-pre' \
    '.version' '1.0.0' \
    '.description' 'Test' \
    '.homepage' 'https://example.com' \
    '.license' 'MIT' \
    '.bin' 'cli' \
    '.artifact' 'cli'

  local result
  result="$(homebrew__generate_formula "$metadata" "https://example.com/v1.0.0" "$tmpdir")"

  [[ "$result" == *"class MybinPre < Formula"* ]]
  [[ "$result" == *'bin.install "cli"'* ]]
  [[ "$result" == *"https://example.com/v1.0.0/cli-1.0.0-aarch64-apple-darwin.tar.gz"* ]]
  [[ "$result" == *"$(sha256sum "$tmpdir/cli-1.0.0-aarch64-apple-darwin.tar.gz" | cut -d' ' -f1)"* ]]
  [[ "$result" != *"mybin-pre-1.0.0"* ]]

  rm -rf "$tmpdir"
}

@test "generate_formula: a tarball missing for any triple fails and writes no formula" {
  local tmpdir
  tmpdir="$(mktemp -d)"
  echo -n "a" > "$tmpdir/mybin-1.0.0-x86_64-apple-darwin.tar.gz"

  local metadata
  @obj metadata '.name' 'mybin' '.version' '1.0.0'

  run homebrew__generate_formula "$metadata" "https://example.com/v1.0.0" "$tmpdir"
  assert_failure
  assert_output --partial "tarball not found: $tmpdir/mybin-1.0.0-aarch64-apple-darwin.tar.gz"
  refute_output --partial "class Mybin"

  rm -rf "$tmpdir"
}

@test "redact_url: credentials before the host are dropped, a bare URL is unchanged" {
  run homebrew__redact_url "https://oauth2:s3cret@git.example/org/tap.git"
  assert_output "https://git.example/org/tap.git"

  run homebrew__redact_url "https://git.example/org/tap.git"
  assert_output "https://git.example/org/tap.git"
}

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

  homebrew__update_tap "$bare_repo" "$formula_rb" "test-tool" "1.0.0"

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

  homebrew__update_tap "$bare_repo" "$formula_rb" "test-tool" "1.0.0"
  homebrew__update_tap "$bare_repo" "$formula_rb" "test-tool" "1.0.0"

  local checkout
  checkout="$(mktemp -d)"
  git clone "$bare_repo" "$checkout" 2>/dev/null

  local commit_count
  commit_count="$(git -C "$checkout" rev-list --count HEAD)"
  assert_equal "$commit_count" "2"

  rm -rf "$bare_repo" "$checkout"
}

@test "build_metadata: all fields present" {
  local result
  result="$(homebrew__build_metadata "insights" "1.2.0" "Knowledge management" "https://example.com" "MIT" "ins")"

  @get name "$result" '.name'
  assert_equal "$name" "insights"
  @get version "$result" '.version'
  assert_equal "$version" "1.2.0"
  @get description "$result" '.description'
  assert_equal "$description" "Knowledge management"
  @get homepage "$result" '.homepage'
  assert_equal "$homepage" "https://example.com"
  @get license "$result" '.license'
  assert_equal "$license" "MIT"
  @get bin "$result" '.bin'
  assert_equal "$bin" "ins"
}

@test "build_metadata: only required fields" {
  local result
  result="$(homebrew__build_metadata "mybin" "0.1.0")"

  @get name "$result" '.name'
  assert_equal "$name" "mybin"
  @get version "$result" '.version'
  assert_equal "$version" "0.1.0"
  @get license "$result" '.license'
  assert_equal "$license" "MIT"

  local has_desc
  has_desc="$(has_member "$result" . description)"
  assert_equal "$has_desc" "false"
}

@test "build_metadata: omits empty optional fields" {
  local result
  result="$(homebrew__build_metadata "tool" "2.0.0" "" "" "Apache-2.0" "")"

  @get license "$result" '.license'
  assert_equal "$license" "Apache-2.0"

  local keys
  keys="$(key_names "$result")"
  assert_equal "$keys" "license,name,version"
}

@test "build_metadata: fails when name is empty" {
  run homebrew__build_metadata "" "1.0.0"
  assert_failure
}

@test "build_metadata: fails when version is empty" {
  run homebrew__build_metadata "tool" ""
  assert_failure
}
