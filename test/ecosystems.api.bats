#!/usr/bin/env bats
# Covers lib/ecosystems/api.sh: the release kind, the ids the manifest
# declares, the version sync reaching every declared ecosystem's adaptor by
# id, their version files gathered with the ecosystems sorted by id, and a
# declared ecosystem with no adaptor refused before any role runs.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/ecosystems/api.sh"

  TMPROOT="$(mktemp -d)"
  export PROJ="$TMPROOT"
  # The manifest reader bound its file at import; point it at this tree.
  __manifest_api_file="$TMPROOT/manifest.json"
}

teardown() {
  rm -rf "$TMPROOT"
}

# A manifest the schema accepts: shellops's own, its ecosystems replaced by
# the object $1, or removed when $1 is empty.
declare_ecosystems() {
  jq --argjson e "${1:-null}" \
    'if $e == null then del(.ecosystems) else .ecosystems = $e end' \
    "$SHELLOPS_DIR/manifest.json" > "$TMPROOT/manifest.json"
}

# The registered adaptor for the ecosystem $1, its roles replaced by ones
# that record what they were asked and name a file of their own.
stub_adaptor() {
  eval "$(kinds_fn "$1" sync_version)() { echo \"${1} sync \$1\" >> \"$TMPROOT/calls\"; }"
  eval "$(kinds_fn "$1" version_files)() { @arr \"${1}.lock\" \"${1}.toml\"; }"
}

@test "ecosystems_names: every release adaptor under lib, cargo among them" {
  run ecosystems_names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.release.op.sh' | wc -l)"
  assert_equal "$(@get "$output" '.[0]')" cargo
}

@test "every release adaptor answers each required role" {
  __missing=""
  for __name in $(@join "$(ecosystems_names)" ' '); do
    for __role in sync_version version_files; do
      command -v "$(kinds_fn "$__name" "$__role")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__role"
    done
  done
  assert_equal "$__missing" ""
}

@test "ecosystems_declared: the ids the manifest declares, sorted" {
  declare_ecosystems '{"cargo": {"path": "engine/Cargo.toml"}}'

  run ecosystems_declared
  assert_success
  assert_output "$(@arr cargo)"
}

@test "ecosystems_declared: a manifest declaring none" {
  declare_ecosystems

  run ecosystems_declared
  assert_success
  assert_output "$(@arr)"
}

@test "ecosystems_sync_version: hands the version to every declared ecosystem's adaptor" {
  declare_ecosystems '{"cargo": {}}'
  stub_adaptor cargo

  run ecosystems_sync_version 1.2.3
  assert_success
  assert_equal "$(cat "$TMPROOT/calls")" "cargo sync 1.2.3"
}

@test "ecosystems_sync_version: a manifest declaring none writes nothing" {
  declare_ecosystems
  stub_adaptor cargo

  run ecosystems_sync_version 1.2.3
  assert_success
  [ ! -e "$TMPROOT/calls" ]
}

@test "ecosystems_version_files: every declared ecosystem's files, the ecosystems sorted by id" {
  declare_ecosystems '{"cargo": {}}'
  stub_adaptor cargo

  run ecosystems_version_files
  assert_success
  assert_output "$(@arr cargo.lock cargo.toml)"
}

@test "ecosystems_version_files: a manifest declaring none names no file" {
  declare_ecosystems

  run ecosystems_version_files
  assert_success
  assert_output "$(@arr)"
}

@test "a declared ecosystem with no registered adaptor is refused by id, before any role runs" {
  declare_ecosystems '{"cargo": {}}'
  stub_adaptor cargo
  # Every adaptor forgotten, as if none had loaded.
  __kinds__NAMES="$(@obj)"

  run ecosystems_sync_version 1.2.3
  assert_failure
  assert_output --partial "Unknown kind: release"

  run ecosystems_version_files
  assert_failure
  assert_output --partial "Unknown kind: release"
  [ ! -e "$TMPROOT/calls" ]
}
