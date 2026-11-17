#!/usr/bin/env bats
# Covers the homebrew-tap site (lib/homebrew/tap.sh, reached through
# lib/sites/api.sh): the plain formula for a stable release and the
# -pre one for a prerelease, the download URLs and sums the formula carries,
# the tarball name apart from the formula's, the credentials on the push, and
# what refuses the put: no tap, a recorded tag elsewhere than the commit, a
# tarball missing. The tap push is stubbed to record what it was handed;
# everything up to it runs against a real repository and real tarballs.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/sites/api.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  make_repo
  export PROJ="$WORK"
  cd "$WORK" || return 1

  # One line per push: the URL, the formula and the version; the formula's
  # text beside it.
  export PUSHES="$BATS_TEST_TMPDIR/pushes"
  export FORMULA="$BATS_TEST_TMPDIR/formula.rb"
  : > "$PUSHES"
  homebrew__update_tap() {
    printf '%s %s %s\n' "$1" "$3" "$4" >> "$PUSHES"
    printf '%s\n' "$2" > "$FORMULA"
  }
  export FORGE_ADMIN_TOKEN=tok

  DIST="$WORK/dist"
  mkdir -p "$DIST"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A repository with a manifest for the tool at a version no test releases,
# one commit on main.
make_repo() {
  git init -q -b main "$WORK"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$WORK/manifest.json" .org '"ksoft"' .repo '"tool"' '."command-name"' '"tool"' .description '"A tool"' .latest '"0.0.1"'
  git_w add manifest.json
  git_w commit -q -m "manifest"
}

# Records version $1 in the manifest, commits, and tags the commit with $1.
release() {
  @encode_string __release__version "$1"
  json_file_with "$WORK/manifest.json" "$WORK/manifest.json" .latest "$__release__version"
  git_w add manifest.json
  git_w commit -q -m "chore: release $1"
  git_w tag -a -m "$1" "$1"
}

# Four tarballs named for $1 at version $2, one per triple the formula reads.
write_tarballs() {
  for triple in x86_64-apple-darwin aarch64-apple-darwin x86_64-unknown-linux-gnu aarch64-unknown-linux-gnu; do
    printf '%s %s %s\n' "$1" "$2" "$triple" > "$DIST/$1-$2-$triple.tar.gz"
  done
}

# A homebrew-tap site on the test tap, reading tarballs from DIST.
tap_target() {
  @obj __tap_target__out '.kind' homebrew-tap '.tap' https://git.test/ksoft/homebrew-tap.git '.outdir' "$DIST"
  println "$__tap_target__out"
}

@test "homebrew-tap: a stable release writes the plain formula, downloading from the GitHub release, with the token on the push" {
  release 1.0.0
  write_tarballs tool 1.0.0

  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$(tap_target)" "$commit"
  assert_success
  assert_equal "$(cat "$PUSHES")" "https://oauth2:tok@git.test/ksoft/homebrew-tap.git tool 1.0.0"
  assert_output --partial "Wrote Formula/tool.rb 1.0.0 to https://git.test/ksoft/homebrew-tap.git."

  run cat "$FORMULA"
  assert_line 'class Tool < Formula'
  assert_line '  desc "A tool"'
  assert_line '  homepage "https://github.com/ksoft/tool"'
  assert_line '  version "1.0.0"'
  assert_line '      url "https://github.com/ksoft/tool/releases/download/1.0.0/tool-1.0.0-aarch64-apple-darwin.tar.gz"'
  assert_line "      sha256 \"$(sha256sum "$DIST/tool-1.0.0-aarch64-apple-darwin.tar.gz" | cut -d' ' -f1)\""
  assert_line '    bin.install "tool"'
}

@test "homebrew-tap: a prerelease writes the -pre formula" {
  release 1.1.0-rc.1
  write_tarballs tool 1.1.0-rc.1

  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$(tap_target)" "$commit"
  assert_success
  assert_equal "$(cat "$PUSHES")" "https://oauth2:tok@git.test/ksoft/homebrew-tap.git tool-pre 1.1.0-rc.1"

  run cat "$FORMULA"
  assert_line 'class ToolPre < Formula'
  assert_line '  version "1.1.0-rc.1"'
  assert_line '      url "https://github.com/ksoft/tool/releases/download/1.1.0-rc.1/tool-1.1.0-rc.1-x86_64-unknown-linux-gnu.tar.gz"'
}

@test "homebrew-tap: a v-prefixed tag keeps the v in the download URL and drops it from the version" {
  json_file_with "$WORK/manifest.json" "$WORK/manifest.next" .latest '"2.0.0"' && mv "$WORK/manifest.next" "$WORK/manifest.json"
  git_w add manifest.json
  git_w commit -q -m "chore: release 2.0.0"
  git_w tag -a -m v2.0.0 v2.0.0
  write_tarballs tool 2.0.0

  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$(tap_target)" "$commit"
  assert_success
  assert_equal "$(cat "$PUSHES")" "https://oauth2:tok@git.test/ksoft/homebrew-tap.git tool 2.0.0"

  run cat "$FORMULA"
  assert_line '  version "2.0.0"'
  assert_line '      url "https://github.com/ksoft/tool/releases/download/v2.0.0/tool-2.0.0-x86_64-apple-darwin.tar.gz"'
}

@test "homebrew-tap: tarballs named apart from the formula are found and linked by their own name" {
  release 1.1.0-rc.1
  write_tarballs cli 1.1.0-rc.1

  @set options "$(tap_target)" '.artifact' cli
  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$options" "$commit"
  assert_success
  assert_equal "$(cat "$PUSHES")" "https://oauth2:tok@git.test/ksoft/homebrew-tap.git tool-pre 1.1.0-rc.1"

  run cat "$FORMULA"
  assert_line 'class ToolPre < Formula'
  assert_line '      url "https://github.com/ksoft/tool/releases/download/1.1.0-rc.1/cli-1.1.0-rc.1-x86_64-apple-darwin.tar.gz"'
  assert_line "      sha256 \"$(sha256sum "$DIST/cli-1.1.0-rc.1-x86_64-apple-darwin.tar.gz" | cut -d' ' -f1)\""
  assert_line '    bin.install "tool"'
}

@test "homebrew-tap: a download base the target names replaces the GitHub release's" {
  release 1.0.0
  write_tarballs tool 1.0.0

  @set options "$(tap_target)" '.asset_url' https://pkgs.test/tool/1.0.0
  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$options" "$commit"
  assert_success

  run cat "$FORMULA"
  assert_line '      url "https://pkgs.test/tool/1.0.0/tool-1.0.0-x86_64-apple-darwin.tar.gz"'
}

@test "homebrew-tap: no token pushes to the tap URL as given" {
  unset FORGE_ADMIN_TOKEN
  release 1.0.0
  write_tarballs tool 1.0.0

  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$(tap_target)" "$commit"
  assert_success
  assert_equal "$(cat "$PUSHES")" "https://git.test/ksoft/homebrew-tap.git tool 1.0.0"
}

@test "homebrew-tap: a site without a tap is refused" {
  release 1.0.0
  write_tarballs tool 1.0.0

  @obj homebrew '.kind' homebrew-tap '.outdir' "$DIST"
  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$homebrew" "$commit"
  assert_failure
  assert_output --partial "a site names its tap, and this one does not"
  assert_equal "$(cat "$PUSHES")" ""
}

@test "homebrew-tap: a recorded tag elsewhere than the commit is refused before any push" {
  release 1.0.0
  write_tarballs tool 1.0.0
  local tagged
  tagged="$(git_w rev-parse HEAD)"
  git_w commit -q --allow-empty -m "after the tag"

  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$(tap_target)" "$commit"
  assert_failure
  assert_output --partial "the recorded tag 1.0.0 is at ${tagged}, not at"
  assert_equal "$(cat "$PUSHES")" ""
}

@test "homebrew-tap: a tarball missing from outdir is refused before any push" {
  release 1.0.0
  printf 'x\n' > "$DIST/tool-1.0.0-x86_64-apple-darwin.tar.gz"

  @obj commit '.commit' "$(git_w rev-parse HEAD)"
  run sites__put tap "$(tap_target)" "$commit"
  assert_failure
  assert_output --partial "tarball not found"
  assert_equal "$(cat "$PUSHES")" ""
}

@test "homebrew-tap: the kind is listed with its summary" {
  run sites__describe
  assert_success
  assert_line --partial "homebrew-tap A Homebrew tap"
}
