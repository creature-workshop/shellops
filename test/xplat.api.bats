#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/xplat/api.sh"
}

# ==========================================================================
# xplat_target_triple
# ==========================================================================

@test "xplat_target_triple: 3-part triple without abi" {
  run xplat_target_triple "aarch64" "apple" "darwin"
  assert_success
  assert_output "aarch64-apple-darwin"
}

@test "xplat_target_triple: 4-part triple with abi" {
  run xplat_target_triple "x86_64" "unknown" "linux" "gnu"
  assert_success
  assert_output "x86_64-unknown-linux-gnu"
}

@test "xplat_target_triple: empty abi treated as 3-part" {
  run xplat_target_triple "x86_64" "apple" "darwin" ""
  assert_success
  assert_output "x86_64-apple-darwin"
}

# ==========================================================================
# xplat_build_triples: default config
# ==========================================================================

@test "xplat_build_triples: default config produces 4 triples" {
  PROJ="$(mktemp -d)"

  run xplat_build_triples
  assert_success

  local count
  count="$(jq_len "$output")"
  assert_equal "$count" "4"

  rm -rf "$PROJ"
}

@test "xplat_build_triples: default config includes all expected triples" {
  PROJ="$(mktemp -d)"

  run xplat_build_triples
  assert_success

  [[ "$(jq_get "$output" '.[0]')" == "x86_64-apple-darwin" ]]
  [[ "$(jq_get "$output" '.[1]')" == "aarch64-apple-darwin" ]]
  [[ "$(jq_get "$output" '.[2]')" == "x86_64-unknown-linux-gnu" ]]
  [[ "$(jq_get "$output" '.[3]')" == "aarch64-unknown-linux-gnu" ]]

  rm -rf "$PROJ"
}

# ==========================================================================
# xplat_build_triples: manifest override
# ==========================================================================

@test "xplat_build_triples: manifest override replaces defaults" {
  PROJ="$(mktemp -d)"
  cat > "$PROJ/manifest.json" <<'JSON'
{
  "name": "test",
  "build-targets": [
    {
      "os": "darwin",
      "vendor": "apple",
      "archs": ["aarch64"]
    }
  ]
}
JSON

  run xplat_build_triples
  assert_success

  local count
  count="$(jq_len "$output")"
  assert_equal "$count" "1"
  [[ "$(jq_get "$output" '.[0]')" == "aarch64-apple-darwin" ]]

  rm -rf "$PROJ"
}

@test "xplat_build_triples: manifest without build-targets falls back to default" {
  PROJ="$(mktemp -d)"
  echo '{"name": "test"}' > "$PROJ/manifest.json"

  run xplat_build_triples
  assert_success

  local count
  count="$(jq_len "$output")"
  assert_equal "$count" "4"

  rm -rf "$PROJ"
}

# ==========================================================================
# schema validation
# ==========================================================================

@test "schema: default config validates against schema" {
  local config default_config schema
  default_config="${SHELLOPS_DIR}/lib/xplat/build_targets.default.json"
  schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"
  config="$(<"$default_config")"

  run jq_validate "$config" "$schema"
  assert_success
}

@test "schema: rejects non-array config" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run jq_validate '{}' "$schema"
  assert_failure
}

@test "schema: rejects empty array" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run jq_validate '[]' "$schema"
  assert_failure
}

@test "schema: rejects target missing required fields" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run jq_validate '[{"os": "linux"}]' "$schema"
  assert_failure
}

@test "schema: rejects empty archs array" {
  local schema="${SHELLOPS_DIR}/lib/xplat/build_targets.schema.json"

  run jq_validate '[{"os": "linux", "vendor": "unknown", "archs": []}]' "$schema"
  assert_failure
}
