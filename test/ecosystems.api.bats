#!/usr/bin/env bats
# Covers lib/ecosystems/api.sh and declaration.sh: the ecosystem kind, the
# ids the repository declares in .ops/config/ecosystems.yaml or the
# manifest, their settings, the version sync reaching every declared ecosystem by id, their
# version files gathered with the ecosystems sorted by id, a method that fails
# failing the list, and a declared ecosystem that is not registered refused
# before any method runs.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/ecosystems/api.sh"

  TMPROOT="$(mktemp -d)"
  export PROJ="$TMPROOT"
}

teardown() {
  rm -rf "$TMPROOT"
}

# A manifest the schema accepts: shellops's own, its ecosystems replaced by
# the object $1, or removed when $1 is empty.
declare_ecosystems() {
  if [ -n "${1:-}" ] && [ "$1" != null ]; then
    json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$TMPROOT/manifest.json" .ecosystems "$1"
  else
    json_file_without "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$TMPROOT/manifest.json" ecosystems
  fi
}

# The registered ecosystem $1, its methods replaced by ones that record what
# they were asked and name a file of their own. kinds__call reaches the
# kind-qualified name; kinds__fn prints the flat one, which a stub there
# does not intercept.
stub_ecosystem() {
  __kinds__fn ecosystem "$1" sync_version
  eval "${__kinds__fn__name}() { echo \"${1} sync \$1\" >> \"$TMPROOT/calls\"; }"
  __kinds__fn ecosystem "$1" version_files
  eval "${__kinds__fn__name}() { @arr __version_files__out \"${1}.lock\" \"${1}.toml\"; println \"\$__version_files__out\"; }"
}

@test "ecosystems__names: every ecosystem plugin under lib, cargo among them" {
  run ecosystems__names
  assert_success
  @len count "$output"
  assert_equal "$count" "$(find "$SHELLOPS_DIR/lib" -name '*.ecosystem.op.sh' | wc -l)"
  @get first "$output" '.[0]'
  assert_equal "$first" cargo
}

@test "every ecosystem answers each required method" {
  __missing=""
  @join joined "$(ecosystems__names)" ' '
  for __name in $joined; do
    for __method in sync_version version_files; do
      command -v "$(kinds__fn "$__name" "$__method")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__method"
    done
  done
  assert_equal "$__missing" ""
}

@test "ecosystems__declared: the ids the manifest declares, sorted" {
  declare_ecosystems '{"cargo": {"path": "engine/Cargo.toml"}}'

  run ecosystems__declared
  assert_success
  @arr names cargo
  assert_output "$names"
}

@test "ecosystems__declared: a manifest declaring none" {
  declare_ecosystems

  run ecosystems__declared
  assert_success
  assert_struct '[]'
}

@test "ecosystems__sync_version: hands the version to every declared ecosystem" {
  declare_ecosystems '{"cargo": {}}'
  stub_ecosystem cargo

  run ecosystems__sync_version 1.2.3
  assert_success
  assert_equal "$(cat "$TMPROOT/calls")" "cargo sync 1.2.3"
}

@test "ecosystems__sync_version: a manifest declaring none writes nothing" {
  declare_ecosystems
  stub_ecosystem cargo

  run ecosystems__sync_version 1.2.3
  assert_success
  [ ! -e "$TMPROOT/calls" ]
}

@test "ecosystems__version_files: every declared ecosystem's files, the ecosystems sorted by id" {
  declare_ecosystems '{"cargo": {}}'
  stub_ecosystem cargo

  run ecosystems__version_files
  assert_success
  @arr files cargo.lock cargo.toml
  assert_output "$files"
}

@test "ecosystems__version_files: a manifest declaring none names no file" {
  declare_ecosystems

  run ecosystems__version_files
  assert_success
  assert_struct '[]'
}

@test "ecosystems__version_files: a method that fails fails the list, so no file goes missing quietly" {
  declare_ecosystems '{"cargo": {}}'
  stub_ecosystem cargo
  __kinds__fn ecosystem cargo version_files
  eval "${__kinds__fn__name}() { error 'cargo ecosystem: cargo is not on PATH'; return 1; }"

  run ecosystems__version_files
  assert_failure
  assert_output --partial "cargo is not on PATH"
  refute_output --partial "cargo.lock"
}

@test "a declared ecosystem that is not registered is refused, before any method runs" {
  declare_ecosystems '{"cargo": {}}'
  stub_ecosystem cargo
  # Every ecosystem forgotten, as if none had loaded.
  unset __kinds__NAMES__ecosystem

  run ecosystems__sync_version 1.2.3
  assert_failure
  assert_output --partial "Unknown kind: ecosystem"

  run ecosystems__version_files
  assert_failure
  assert_output --partial "Unknown kind: ecosystem"
  [ ! -e "$TMPROOT/calls" ]
}

@test "ecosystems__declaration: .ops/config/ecosystems.yaml when the repository has one, the manifest otherwise" {
  declare_ecosystems '{"cargo": {"path": "old/Cargo.toml"}}'
  assert_equal "$(ecosystems__setting cargo path)" "old/Cargo.toml"

  mkdir -p "$TMPROOT/.ops/config"
  printf 'cargo:\n  path: engine/Cargo.toml\n  workspace: true\n' > "$TMPROOT/.ops/config/ecosystems.yaml"
  @join joined "$(ecosystems__declared)" ' '
  assert_equal "$joined" "cargo"
  assert_equal "$(ecosystems__setting cargo path)" "engine/Cargo.toml"
  assert_equal "$(ecosystems__setting cargo workspace)" "true"
  assert_equal "$(ecosystems__setting cargo missing a-default)" "a-default"
}

@test "ecosystems__declaration: shellops's own config declares cargo under engine/" {
  export PROJ="$SHELLOPS_DIR"
  @obj __manifest__API_CACHE
  @join joined "$(ecosystems__declared)" ' '
  assert_equal "$joined" "cargo"
  assert_equal "$(ecosystems__setting cargo path)" "engine/Cargo.toml"
}
