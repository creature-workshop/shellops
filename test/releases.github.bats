#!/usr/bin/env bats
# Covers releases__release_publish_github: the gate below which no release opens, the
# wait for the mirrored tag, the release found or created and how it is
# flagged, the SHA256SUMS written beside the artifacts, and the uploads a
# second run leaves out; and releases__release_github_pipeline_options, what a tag
# pipeline hands it. The GitHub calls are stubbed to record what they were
# handed.

setup() {
  load helpers/json_setup.bash

  export PROJ="$BATS_TEST_TMPDIR"
  jq '.org = "ksoft" | .repo = "tool"' "$SHELLOPS_DIR/manifest.json" > "$PROJ/manifest.json"
  source "$SHELLOPS_DIR/lib/releases/github.sh"
  # The manifest reader bound its file at import; point it at this tree.
  __manifest__api_file="$PROJ/manifest.json"

  # One line per call: the verb and what it was handed.
  export CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  # The release GitHub already holds for the tag, when the test writes one.
  export EXISTING="$BATS_TEST_TMPDIR/existing.json"

  releases__release_recorded_tag() { echo v1.2.3; }
  unset CI_PROJECT_URL
  github__wait_for_tag() { echo "wait $(@get "$1" '.tag') $(@get "$1" '.timeout')" >> "$CALLS"; }
  github__release_for_tag() { cat "$EXISTING" 2>/dev/null || true; }
  github_create_release() {
    echo "create $(@get "$1" '.owner')/$(@get "$1" '.repo') $(@get "$1" '.tag_name') prerelease=$(@get "$1" '.prerelease') body=$(@get "$1" '.body')" >> "$CALLS"
    echo '{"id":9,"assets":[]}'
  }
  github_upload_artifact() {
    echo "upload $(@get "$1" '.release_id') $(@get "$1" '.filename') $(@get "$1" '.token')" >> "$CALLS"
    echo '{"id":1}'
  }

  DIST="$BATS_TEST_TMPDIR/dist"
  mkdir -p "$DIST"
  printf 'aaa\n' > "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  printf 'bbb\n' > "$DIST/tool-1.0.0-aarch64-apple-darwin.tar.gz"
}

# The publish options for tag $1, uploading both tarballs from DIST.
opts() {
  @patch "$(releases__release_github_options)" \
    '.tag' "$1" \
    '.artifacts' "$(@arr "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz" "$DIST/tool-1.0.0-aarch64-apple-darwin.tar.gz")" \
    '.outdir' "$DIST" \
    '.token' tok
}

@test "releases__release_publish_github: a tag below the gate gets no release and asks GitHub nothing" {
  run releases__release_publish_github "$(opts v1.0.0-dev.3)"
  assert_success
  assert_output --partial "v1.0.0-dev.3 is below the beta gate: no GitHub release"
  assert_equal "$(cat "$CALLS")" ""

  run releases__release_publish_github "$(opts v1.0.0-alpha.1)"
  assert_success
  assert_equal "$(cat "$CALLS")" ""
}

@test "releases__release_publish_github: the gate is the caller's to set" {
  run releases__release_publish_github "$(@set "$(opts v1.0.0-alpha.1)" '.gate' alpha)"
  assert_success
  grep -q "^create ksoft/tool v1.0.0-alpha.1 prerelease=true" "$CALLS"
}

@test "releases__release_publish_github: a beta waits for the tag, opens a prerelease, and uploads the tarballs with their sums" {
  run releases__release_publish_github "$(opts v1.0.0-beta.1)"
  assert_success
  assert_equal "$(cat "$CALLS")" "wait v1.0.0-beta.1 420
create ksoft/tool v1.0.0-beta.1 prerelease=true body=Release v1.0.0-beta.1
upload 9 tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz tok
upload 9 tool-1.0.0-aarch64-apple-darwin.tar.gz tok
upload 9 SHA256SUMS tok"
  assert_output --partial "Published GitHub release v1.0.0-beta.1: 3 uploaded, 0 already there"
  assert_equal "$(cat "$DIST/SHA256SUMS")" "$(cd "$DIST" && sha256sum tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz tool-1.0.0-aarch64-apple-darwin.tar.gz)"
}

@test "releases__release_publish_github: a stable tag is the release itself, with the body it was given" {
  run releases__release_publish_github "$(@set "$(opts v1.0.0)" '.body' "See the notes at https://x/-/releases/v1.0.0")"
  assert_success
  grep -q "^create ksoft/tool v1.0.0 prerelease=false body=See the notes at https://x/-/releases/v1.0.0$" "$CALLS"
}

@test "releases__release_publish_github: a release the tag already carries is kept, and only the assets it lacks go up" {
  echo '{"id":4,"assets":[{"name":"tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz"},{"name":"SHA256SUMS"}]}' > "$EXISTING"

  run releases__release_publish_github "$(opts v1.0.0)"
  assert_success
  assert_output --partial "GitHub already carries the release for v1.0.0 (id 4)"
  assert_equal "$(cat "$CALLS")" "wait v1.0.0 420
upload 4 tool-1.0.0-aarch64-apple-darwin.tar.gz tok"
  assert_output --partial "1 uploaded, 2 already there"
}

@test "releases__release_publish_github: a second run of the same tag uploads nothing" {
  echo '{"id":4,"assets":[{"name":"tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz"},{"name":"tool-1.0.0-aarch64-apple-darwin.tar.gz"},{"name":"SHA256SUMS"}]}' > "$EXISTING"

  run releases__release_publish_github "$(opts v1.0.0)"
  assert_success
  assert_equal "$(cat "$CALLS")" "wait v1.0.0 420"
  assert_output --partial "0 uploaded, 3 already there"
}

@test "releases__release_publish_github: a wait that runs out creates nothing" {
  github__wait_for_tag() { error "Timed out"; return 1; }

  run releases__release_publish_github "$(opts v1.0.0)"
  assert_failure
  assert_equal "$(cat "$CALLS")" ""
}

@test "releases__release_publish_github: no artifacts publishes the release alone and writes no sums" {
  run releases__release_publish_github "$(@set "$(opts v1.0.0)" '.artifacts' "$(@arr)")"
  assert_success
  assert_equal "$(cat "$CALLS")" "wait v1.0.0 420
create ksoft/tool v1.0.0 prerelease=false body=Release v1.0.0"
  [ ! -f "$DIST/SHA256SUMS" ]
}

@test "releases__release_publish_github: a release GitHub refuses to create fails before any upload" {
  github_create_release() { echo '{"message":"Validation Failed"}'; }

  run releases__release_publish_github "$(opts v1.0.0)"
  assert_failure
  assert_output --partial "Failed to create the GitHub release for v1.0.0"
  run ! grep -q '^upload' "$CALLS"
}

@test "releases__release_publish_github: without a tag it fails" {
  run releases__release_publish_github "$(releases__release_github_options)"
  assert_failure
  assert_output --partial "no tag to publish"
}

@test "releases__release_github_pipeline_options: the recorded tag, the file's paths, the sums beside it, and the token" {
  export GITHUB_TOKEN=tok
  tarball__save_artifacts "$DIST" "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz" > /dev/null

  run releases__release_github_pipeline_options "$DIST/artifacts.json"
  assert_success
  assert_equal "$(@get "$output" '.tag')" v1.2.3
  assert_equal "$(@get "$output" '.artifacts[0]')" "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  assert_equal "$(@get "$output" '.outdir')" "$DIST"
  assert_equal "$(@get "$output" '.body')" ""
  assert_equal "$(@get "$output" '.token')" tok
  assert_equal "$(@get "$output" '.gate')" beta
}

@test "releases__release_github_pipeline_options: an artifacts file that does not exist gives the release no assets" {
  run --separate-stderr releases__release_github_pipeline_options "$DIST/absent.json"
  assert_success
  assert_equal "$(@get "$output" '.artifacts')" "[]"
  grep -q "publishing the release without assets" <<< "$stderr"
}

@test "releases__release_github_pipeline_options: no file at all gives no assets and the working directory for the sums" {
  run releases__release_github_pipeline_options ""
  assert_success
  assert_equal "$(@get "$output" '.artifacts')" "[]"
  assert_equal "$(@get "$output" '.outdir')" "."
}

@test "releases__release_github_pipeline_options: on GitLab CI the body links the release on the canonical forge" {
  export CI_PROJECT_URL=https://gitlab.test/ksoft/tool
  run releases__release_github_pipeline_options ""
  assert_success
  assert_equal "$(@get "$output" '.body')" "See the full release notes at https://gitlab.test/ksoft/tool/-/releases/v1.2.3"
}

@test "releases__release_github_pipeline_options: a version no tag records fails" {
  releases__release_recorded_tag() { error "no tag"; return 1; }
  run releases__release_github_pipeline_options ""
  assert_failure
}
