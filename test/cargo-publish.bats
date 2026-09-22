#!/usr/bin/env bats

# Covers action cargo publish's contract: every crate shape reaches
# cargo__workspace_publish with the flags the caller gave, the version read
# from the metadata, and never a cargo publish of its own.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/actions/cargo/publish"

  function cargo__metadata() {
    echo '{"packages": [{"name": "insights", "version": "0.18.3-dev.3"}]}'
  }
  function cargo__workspace_publish() {
    echo "WORKSPACE_PUBLISH:$*"
  }
  function cargo() {
    echo "cargo ran directly: $*"
    return 1
  }
}

@test "main: a single crate publishes through cargo__workspace_publish with the gate and the manifest" {
  run main --confidence-gate beta --cargo-path ./Cargo.toml
  assert_success
  assert_output "WORKSPACE_PUBLISH:0.18.3-dev.3 --cargo-path ./Cargo.toml --confidence-gate beta"
  refute_output --partial "cargo ran directly"
}

@test "main: --registry, --dry-run and --internal-registry reach cargo__workspace_publish" {
  run main --registry crates-io --dry-run --internal-registry forge
  assert_success
  assert_output "WORKSPACE_PUBLISH:0.18.3-dev.3 --registry crates-io --dry-run --internal-registry forge"
}

@test "main: with no options publishes the version to the default registry" {
  run main
  assert_success
  assert_output "WORKSPACE_PUBLISH:0.18.3-dev.3"
}

@test "main: an unknown option fails with the usage" {
  run main --bogus
  assert_failure
  assert_output --partial "Unknown option: --bogus"
  refute_output --partial "WORKSPACE_PUBLISH"
}
