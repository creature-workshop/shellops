#!/usr/bin/env bats
# Covers lib/terraform/_install.sh: the zip's name and URLs for this platform,
# the pinned install into the tools home checked against the published sum,
# with terraform on the recorded PATH, and the uninstall. The download is a
# stub that hands over the fixture zip and the fixture sums.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/terraform/api.sh"
  import "$SHELLOPS_DIR/lib/terraform/fixtures.sh"

  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export TERRAFORM_HOME="$BATS_TEST_TMPDIR/tools/terraform"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  VERSION="$(terraform__fixture_version)"
  PACKAGE="$(terraform__fixture_package "$BATS_TEST_TMPDIR/package" "$(terraform__zip_name "$VERSION")")"
  SUMS="$(terraform__fixture_sums "$BATS_TEST_TMPDIR/package" "$PACKAGE")"
}

# A download that hands over the fixture sums for the sums URL and the
# fixture zip for any other.
serve_release() {
  http__download() {
    case "$1" in
      *SHA256SUMS) cp "$SUMS" "$2" ;;
      *) cp "$PACKAGE" "$2" ;;
    esac
  }
}

# A download the network refused.
refuse_download() {
  http__download() { return 1; }
}

@test "terraform__zip_name: names the version and the platform the way HashiCorp does" {
  case "$(uname -m)" in
    x86_64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) skip "no terraform build for $(uname -m)" ;;
  esac
  case "$(uname -s)" in
    Darwin) os=darwin ;;
    *) os=linux ;;
  esac

  run terraform__zip_name 1.16.4
  assert_success
  assert_output "terraform_1.16.4_${os}_${arch}.zip"
}

@test "terraform__zip_name: the platform is xplat's spelling of the host" {
  run terraform__zip_name 1.16.4
  assert_output "terraform_1.16.4_$(xplat__os)_$(xplat__arch).zip"
}

@test "terraform__zip_url and terraform__sums_url: under the version's directory on releases.hashicorp.com" {
  run terraform__zip_url 1.16.4
  assert_success
  assert_output "https://releases.hashicorp.com/terraform/1.16.4/$(terraform__zip_name 1.16.4)"

  run terraform__sums_url 1.16.4
  assert_success
  assert_output "https://releases.hashicorp.com/terraform/1.16.4/terraform_1.16.4_SHA256SUMS"
}

@test "terraform__installed: false until the binary sits in the version's install dir, then true" {
  [ "$(terraform__installed "$VERSION")" = false ]
  mkdir -p "$TERRAFORM_HOME/terraform-$VERSION"
  printf '#!/bin/sh\n' > "$TERRAFORM_HOME/terraform-$VERSION/terraform"
  chmod +x "$TERRAFORM_HOME/terraform-$VERSION/terraform"
  [ "$(terraform__installed "$VERSION")" = true ]
}

@test "terraform__install: without a version it fails, since ops.lock is the one pin" {
  run terraform__install ""
  assert_failure
  assert_output --partial "ops.lock pins it"
}

@test "terraform__install: unpacks the zip into the tools home and terraform answers the pinned version" {
  serve_release

  run terraform__install "$VERSION"
  assert_success
  assert_output --partial "terraform $VERSION ready"

  [ "$(terraform__installed "$VERSION")" = true ]
  run "$TERRAFORM_HOME/terraform-$VERSION/terraform" version
  assert_output "Terraform v$VERSION"
}

@test "terraform__install: puts the install dir on PATH for this shell and every later one" {
  serve_release

  terraform__install "$VERSION"
  run terraform version
  assert_success
  assert_output "Terraform v$VERSION"
  grep -q "terraform-$VERSION" "$PROJ/.ops/cache/env.sh"
}

@test "terraform__install: a version already installed is only put on PATH" {
  serve_release
  terraform__install "$VERSION"
  refuse_download

  run terraform__install "$VERSION"
  assert_success
  assert_output --partial "already installed"
  [ "$(terraform__installed "$VERSION")" = true ]
}

@test "terraform__install: a download the network refused installs nothing" {
  refuse_download

  run terraform__install "$VERSION"
  assert_failure
  [ "$(terraform__installed "$VERSION")" = false ]
}

@test "terraform__install: a zip that does not match its published sum installs nothing" {
  SUMS="$(terraform__fixture_sums "$BATS_TEST_TMPDIR/wrong" "$PACKAGE" "$(printf '%064d' 0)")"
  serve_release

  run terraform__install "$VERSION"
  assert_failure
  assert_output --partial "does not match its published sum"
  [ "$(terraform__installed "$VERSION")" = false ]
}

@test "terraform__install: sums that list no zip of this name install nothing" {
  : > "$BATS_TEST_TMPDIR/package/SHA256SUMS"
  serve_release

  run terraform__install "$VERSION"
  assert_failure
  assert_output --partial "list no"
  [ "$(terraform__installed "$VERSION")" = false ]
}

@test "terraform__uninstall: removes the version from the tools home" {
  serve_release
  terraform__install "$VERSION"

  terraform__uninstall "$VERSION"
  [ ! -d "$TERRAFORM_HOME/terraform-$VERSION" ]
  [ "$(terraform__installed "$VERSION")" = false ]
}
