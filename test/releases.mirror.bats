#!/usr/bin/env bats
# Covers releases__mirror__pipeline_options: what a tag pipeline hands the
# publish of its release on another forge.

setup() {
  load helpers/json_setup.bash

  export PROJ="$BATS_TEST_TMPDIR"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$PROJ/manifest.json" .org '"ksoft"' .repo '"tool"'
  source "$SHELLOPS_DIR/lib/releases/mirror.sh"

  releases__release_recorded_tag() { echo v1.2.3; }
  # The forge of the run is stubbed: where its release of a tag is.
  forge__repository() { echo '{"owner":"ksoft","repo":"tool"}'; }
  forge__release_url() { @get __setup__tag "$2" '.tag'; @get __setup__repo "$2" '.repo'; @copy "$1" "https://forge.test/$__setup__repo/releases/$__setup__tag"; }
  DEFAULTS='{"forge":"github","owner":"acme","repo":"mirror","gate":"beta"}'

  DIST="$BATS_TEST_TMPDIR/dist"
  mkdir -p "$DIST"
  printf 'aaa\n' > "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
}

@test "releases__mirror__pipeline_options: the defaults it was given, with the recorded tag, the file's paths and the sums beside it" {
  tarball__save_artifacts "$DIST" "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz" > /dev/null

  run printing releases__mirror__pipeline_options "$DEFAULTS" "$DIST/artifacts.json"
  assert_success
  @get tag "$output" '.tag'
  assert_equal "$tag" v1.2.3
  @get artifacts "$output" '.artifacts[0]'
  assert_equal "$artifacts" "$DIST/tool-1.0.0-x86_64-unknown-linux-gnu.tar.gz"
  @get outdir "$output" '.outdir'
  assert_equal "$outdir" "$DIST"
  @get owner "$output" '.owner'
  assert_equal "$owner" acme
  @get gate "$output" '.gate'
  assert_equal "$gate" beta
}

@test "releases__mirror__pipeline_options: an artifacts file that does not exist gives the release no assets" {
  run --separate-stderr printing releases__mirror__pipeline_options "$DEFAULTS" "$DIST/absent.json"
  assert_success
  @get artifacts "$output" '.artifacts'
  assert_equal "$(json_of "$artifacts")" "[]"
  grep -q "publishing the release without assets" <<< "$stderr"
}

@test "releases__mirror__pipeline_options: no file at all gives no assets and the working directory for the sums" {
  run printing releases__mirror__pipeline_options "$DEFAULTS" ""
  assert_success
  @get artifacts "$output" '.artifacts'
  assert_equal "$(json_of "$artifacts")" "[]"
  @get outdir "$output" '.outdir'
  assert_equal "$outdir" "."
}

@test "releases__mirror__pipeline_options: the body links the release of the tag on the forge of the run" {
  run printing releases__mirror__pipeline_options "$DEFAULTS" ""
  assert_success
  @get body "$output" '.body'
  assert_equal "$body" "See the full release notes at https://forge.test/tool/releases/v1.2.3"
}

@test "releases__mirror__pipeline_options: a version no tag records fails" {
  releases__release_recorded_tag() { error "no tag"; return 1; }
  run printing releases__mirror__pipeline_options "$DEFAULTS" ""
  assert_failure
}
