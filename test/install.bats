#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/install"

  FAKE_SHELLOPS="$(mktemp -d)"
  FAKE_PROJ="$(mktemp -d)"
}

teardown() {
  rm -rf "$FAKE_SHELLOPS" "$FAKE_PROJ"
}

reset_state() {
  export SHELLOPS_DIR="$FAKE_SHELLOPS"
  export PROJ="$FAKE_PROJ"
  __tools_api__lockfile="$FAKE_PROJ/ops.lock"
  __tools_api__registry='{}'
  __tools_api__order='[]'
}

write_lockfile() {
  local dir="$1"
  cat > "$dir/ops.lock" <<< "$2"
}

# ==========================================================================
# __tools_api__parse_manifest: lockfile layering
# ==========================================================================

@test "parse_manifest: reads consumer lockfile" {
  reset_state
  export SHELLOPS_DIR="$FAKE_PROJ"

  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "mytool": { "version": "1.0.0" }
    }
  }'

  __tools_api__parse_manifest

  local strategy version
  strategy=$(jq_get "$__tools_api__registry" '."mytool".strategy')
  version=$(jq_get "$__tools_api__registry" '."mytool".version')
  assert_equal "$strategy" "cargo-install"
  assert_equal "$version" "1.0.0"
}

@test "parse_manifest: falls back to shellops lockfile when consumer has none" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "cargo-install": {
      "shared-tool": { "version": "2.0.0" }
    }
  }'

  __tools_api__parse_manifest

  local strategy version
  strategy=$(jq_get "$__tools_api__registry" '."shared-tool".strategy')
  version=$(jq_get "$__tools_api__registry" '."shared-tool".version')
  assert_equal "$strategy" "cargo-install"
  assert_equal "$version" "2.0.0"
}

@test "parse_manifest: merges both lockfiles without overlap" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "cargo-install": {
      "shared-tool": { "version": "1.0.0" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "go-install": {
      "proj-tool": { "version": "3.0.0", "pkg": "example.com/proj-tool" }
    }
  }'

  __tools_api__parse_manifest

  assert_equal "$(jq_get "$__tools_api__registry" '."shared-tool".strategy')" "cargo-install"
  assert_equal "$(jq_get "$__tools_api__registry" '."proj-tool".strategy')" "go-install"
}

@test "parse_manifest: consumer lockfile overrides shellops entry" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "cargo-install": {
      "mytool": { "version": "1.0.0" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "mytool": { "version": "2.5.0" }
    }
  }'

  __tools_api__parse_manifest

  assert_equal "$(jq_get "$__tools_api__registry" '."mytool".version')" "2.5.0"
}

@test "parse_manifest: consumer can override strategy for the same tool" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "local": {
      "mytool": { "version": "1.0.0" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "mytool": { "version": "1.0.0" }
    }
  }'

  __tools_api__parse_manifest

  assert_equal "$(jq_get "$__tools_api__registry" '."mytool".strategy')" "cargo-install"
}

@test "parse_manifest: errors when no lockfile exists anywhere" {
  reset_state

  run __tools_api__parse_manifest
  assert_failure
  assert_output --partial "No ops.lock found"
}

@test "parse_manifest: self-mode only reads one file" {
  reset_state
  export SHELLOPS_DIR="$FAKE_PROJ"

  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "self-tool": { "version": "1.0.0" }
    }
  }'

  __tools_api__parse_manifest

  local count
  count=$(jq_len "$__tools_api__registry")
  assert_equal "$count" "1"
  assert_equal "$(jq_get "$__tools_api__registry" '."self-tool".version')" "1.0.0"
}

@test "parse_manifest: empty shellops lockfile is tolerated" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{}'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "proj-tool": { "version": "1.0.0" }
    }
  }'

  __tools_api__parse_manifest

  assert_equal "$(jq_get "$__tools_api__registry" '."proj-tool".version')" "1.0.0"
}

@test "parse_manifest: multiple tools across strategies merge correctly" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "local": {
      "linter": { "version": "0.9.0" }
    },
    "cargo-install": {
      "formatter": { "version": "1.0.0" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "absorber": { "version": "0.9.0" }
    }
  }'

  __tools_api__parse_manifest

  assert_equal "$(jq_get "$__tools_api__registry" '."linter".strategy')" "local"
  assert_equal "$(jq_get "$__tools_api__registry" '."formatter".strategy')" "cargo-install"
  assert_equal "$(jq_get "$__tools_api__registry" '."absorber".strategy')" "cargo-install"

  local count
  count=$(jq_len "$__tools_api__registry")
  assert_equal "$count" "3"
}
