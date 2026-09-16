#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash
  REAL_SHELLOPS_DIR="$SHELLOPS_DIR"
  source "$SHELLOPS_DIR/cli/install"
  # The kinds loader reaches the interpreter through SHELLOPS_DIR on the
  # first plugin load; reset_state points that at a fake, so load it now.
  import "$SHELLOPS_DIR/interpreter/api.sh"

  resolver="$(@obj \
    '.registry' '{}' \
    '.order'    '[]' \
    '.channels' '{}' \
    '.tools'    '[]'
  )"
  __tools_api__load_channels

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
  __tools_api__scripts_dir="$FAKE_PROJ/plugins/tools"
  resolver=$(@set "$resolver" \
    '.registry' '{}' \
    '.order'    '[]' \
    '.tools'    '[]')
}

write_lockfile() {
  local dir="$1"
  cat > "$dir/ops.lock" <<< "$2"
}

stub_go() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/go"
  chmod +x "$BATS_TEST_TMPDIR/bin/go"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "parse_manifest: reads consumer lockfile" {
  reset_state
  export SHELLOPS_DIR="$FAKE_PROJ"

  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "mytool": { "version": "1.0.0" }
    }
  }'

  __tools_api__parse_manifest

  local channel version
  channel=$(@get "$resolver" '.registry."mytool".channel')
  version=$(@get "$resolver" '.registry."mytool".version')
  assert_equal "$channel" "cargo-install"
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

  local channel version
  channel=$(@get "$resolver" '.registry."shared-tool".channel')
  version=$(@get "$resolver" '.registry."shared-tool".version')
  assert_equal "$channel" "cargo-install"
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

  assert_equal "$(@get "$resolver" '.registry."shared-tool".channel')" "cargo-install"
  assert_equal "$(@get "$resolver" '.registry."proj-tool".channel')" "go-install"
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

  assert_equal "$(@get "$resolver" '.registry."mytool".version')" "2.5.0"
}

@test "parse_manifest: consumer can override channel for the same tool" {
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

  assert_equal "$(@get "$resolver" '.registry."mytool".channel')" "cargo-install"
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
  count=$(@get "$resolver" '.registry|length')
  assert_equal "$count" "1"
  assert_equal "$(@get "$resolver" '.registry."self-tool".version')" "1.0.0"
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

  assert_equal "$(@get "$resolver" '.registry."proj-tool".version')" "1.0.0"
}

@test "parse_manifest: multiple tools across channels merge correctly" {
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

  assert_equal "$(@get "$resolver" '.registry."linter".channel')" "local"
  assert_equal "$(@get "$resolver" '.registry."formatter".channel')" "cargo-install"
  assert_equal "$(@get "$resolver" '.registry."absorber".channel')" "cargo-install"

  local count
  count=$(@get "$resolver" '.registry|length')
  assert_equal "$count" "3"
}

@test "inject_channel_dependencies: cargo-install injects rustup dependency" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "system": {
      "build-essential": { "version": "" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "mytool": { "version": "1.0.0" }
    }
  }'

  __tools_api__parse_manifest
  __tools_api__inject_channel_dependencies

  assert_equal "$(@get "$resolver" '.registry."rustup".channel')" "script"
  assert_equal "$(@get "$resolver" '.registry."rustup".version')" "1.28.2"
  assert_equal "$(jq -c '.registry."rustup".needs' <<< "$resolver")" '["build-essential"]'
  assert_equal "$(jq -c '.registry."mytool".needs' <<< "$resolver")" '["rustup"]'
}

@test "inject_channel_dependencies: cargo-binstall injects toolchain chain in order" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "system": {
      "build-essential": { "version": "" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-binstall": {
      "eza": { "version": "0.23.4" }
    }
  }'

  __tools_api__parse_manifest
  __tools_api__inject_channel_dependencies

  local order
  order=$(__tools_api__resolve_order "$(@get "$resolver" '.registry')")
  resolver=$(@set "$resolver" '.order' "$order")

  assert_equal "$(@get "$resolver" '.registry."cargo-binstall".channel')" "cargo-install"
  assert_equal "$(@get "$resolver" '.registry."cargo-binstall".version')" "1.18.0"
  assert_equal "$(jq -c '.registry."cargo-binstall".needs' <<< "$resolver")" '["rustup"]'
  assert_equal "$(jq -c '.registry."eza".needs' <<< "$resolver")" '["cargo-binstall"]'
  assert_equal "$(@get "$resolver" '.order[0]')" "build-essential"
  assert_equal "$(@get "$resolver" '.order[1]')" "rustup"
  assert_equal "$(@get "$resolver" '.order[2]')" "cargo-binstall"
  assert_equal "$(@get "$resolver" '.order[3]')" "eza"
}

@test "inject_channel_dependencies: go-install injects go dependency" {
  reset_state

  write_lockfile "$FAKE_PROJ" '{
    "go-install": {
      "lefthook": { "version": "1.13.6", "pkg": "github.com/evilmartians/lefthook" }
    }
  }'

  __tools_api__parse_manifest
  __tools_api__inject_channel_dependencies

  assert_equal "$(@get "$resolver" '.registry."go".channel')" "script"
  assert_equal "$(@get "$resolver" '.registry."go".version')" "1.25.5"
  assert_equal "$(jq -c '.registry."lefthook".needs' <<< "$resolver")" '["go"]'
}

@test "inject_channel_dependencies: explicit channel dependencies are not overwritten" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "system": {
      "build-essential": { "version": "" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "cargo-install": {
      "cargo-binstall": { "version": "9.9.9" }
    },
    "cargo-binstall": {
      "eza": { "version": "0.23.4" }
    }
  }'

  __tools_api__parse_manifest
  __tools_api__inject_channel_dependencies

  assert_equal "$(@get "$resolver" '.registry."cargo-binstall".version')" "9.9.9"
  assert_equal "$(jq -c '.registry."cargo-binstall".needs' <<< "$resolver")" '["rustup"]'
}

# An installer or uninstaller script under $FAKE_PROJ/plugins/tools whose
# last command exits with the given status.
write_tool_script() {
  mkdir -p "$FAKE_PROJ/plugins/tools"
  printf '#!/usr/bin/env bash\necho "ran %s"\nexit %s\n' "$1" "$2" > "$FAKE_PROJ/plugins/tools/$1"
}

@test "register_script_paths: the project's scripts land on the tool's entry" {
  reset_state
  write_tool_script mytool.installer.sh 0
  write_tool_script mytool.uninstaller.sh 0
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "mytool": { "version": "1.0.0" }
    }
  }'
  __tools_api__parse_manifest

  __tools_api__register_script_paths

  assert_equal \
    "$(@get "$resolver" '.registry."mytool".installer_path')" \
    "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  assert_equal \
    "$(@get "$resolver" '.registry."mytool".uninstaller_path')" \
    "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh"
}

# The demo tool plugin, as shellops or a project would ship it, under
# <root>/plugins/tools; the project's says so in its summary.
write_tool_plugin() {
  mkdir -p "$1/plugins/tools"
  cp "$TEST_DIR/fixtures/toolchain/$2demo.tool.op.sh" "$1/plugins/tools/demo.tool.op.sh"
}

@test "register_script_paths: a script channel tool with a plugin records it and needs no scripts" {
  reset_state
  write_tool_plugin "$FAKE_PROJ" ""
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "demo": { "version": "1.0.0" }
    }
  }'
  __tools_api__parse_manifest

  run __tools_api__register_script_paths
  assert_success
  __tools_api__register_script_paths
  assert_equal \
    "$(@get "$resolver" '.registry."demo".plugin_path')" \
    "$FAKE_PROJ/plugins/tools/demo.tool.op.sh"
}

@test "register_script_paths: the project's plugin wins the name shellops also ships" {
  reset_state
  write_tool_plugin "$FAKE_SHELLOPS" ""
  write_tool_plugin "$FAKE_PROJ" "project/"
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "demo": { "version": "1.0.0" }
    }
  }'
  __tools_api__parse_manifest
  __tools_api__register_script_paths

  __script_channel__load_plugin demo "$(@get "$resolver" '.registry."demo"')"
  run toolchain__tool__summary demo
  assert_output "A demo tool, the project's."
}

@test "register_script_paths: a script channel tool with no scripts is named and refused" {
  reset_state
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "mytool": { "version": "1.0.0" }
    }
  }'
  __tools_api__parse_manifest

  run __tools_api__register_script_paths
  assert_failure
  assert_output --partial "script tool 'mytool' is missing a .installer.sh"
  assert_output --partial "script tool 'mytool' is missing a .uninstaller.sh"
}

@test "register_script_paths: a script with no counterpart is named and refused" {
  reset_state
  write_tool_script orphan.installer.sh 0
  write_lockfile "$FAKE_PROJ" '{
    "system": {
      "jq": { "version": "1.7.1" }
    }
  }'
  __tools_api__parse_manifest

  run __tools_api__register_script_paths
  assert_failure
  assert_output --partial "Found orphan.installer.sh but no matching orphan.uninstaller.sh"
}

@test "script channel: an installer that succeeds installs quietly" {
  reset_state
  write_tool_script mytool.installer.sh 0

  run __script_channel__install mytool "$(@obj '.installer_path' "$FAKE_PROJ/plugins/tools/mytool.installer.sh")"
  assert_success
  assert_output "ran mytool.installer.sh"
}

@test "script channel: an installer that fails fails the install" {
  reset_state
  write_tool_script mytool.installer.sh 3

  run __script_channel__install mytool "$(@obj '.installer_path' "$FAKE_PROJ/plugins/tools/mytool.installer.sh")"
  assert_failure 3
  assert_output "ran mytool.installer.sh"
}

@test "script channel: an uninstaller that succeeds uninstalls quietly" {
  reset_state
  write_tool_script mytool.uninstaller.sh 0

  run __script_channel__uninstall mytool "$(@obj '.uninstaller_path' "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh")"
  assert_success
  assert_output "ran mytool.uninstaller.sh"
}

@test "script channel: an uninstaller that fails fails the uninstall" {
  reset_state
  write_tool_script mytool.uninstaller.sh 1

  run __script_channel__uninstall mytool "$(@obj '.uninstaller_path' "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh")"
  assert_failure
}

@test "script channel: a tool with a plugin is provisioned by the plugin, not a script" {
  reset_state
  write_tool_plugin "$FAKE_PROJ" ""
  requirements="$(@obj \
    '.version'     1.2.3 \
    '.marker'      "$FAKE_PROJ/marker" \
    '.plugin_path' "$FAKE_PROJ/plugins/tools/demo.tool.op.sh"
  )"

  run __script_channel__install demo "$requirements"
  assert_success
  assert_output "installed demo 1.2.3"

  run __script_channel__uninstall demo "$requirements"
  assert_success
  assert_output "uninstalled demo 1.2.3"
}

@test "script channel: a plugin that does not load fails the install, naming the role it lacks" {
  reset_state
  mkdir -p "$FAKE_PROJ/plugins/tools"
  cp "$TEST_DIR/fixtures/toolchain/demo.tool.op.sh" "$FAKE_PROJ/plugins/tools/other.tool.op.sh"

  run __script_channel__install other "$(@obj '.plugin_path' "$FAKE_PROJ/plugins/tools/other.tool.op.sh")"
  assert_failure
  assert_output --partial "tool other missing required role(s)"
}

@test "script channel probe: a plugin answering installed judges its tool" {
  reset_state
  write_tool_plugin "$FAKE_PROJ" ""
  requirements="$(@obj \
    '.version'     1.2.3 \
    '.marker'      "$FAKE_PROJ/marker" \
    '.plugin_path' "$FAKE_PROJ/plugins/tools/demo.tool.op.sh"
  )"

  run __script_channel__installed demo "$requirements"
  assert_output false
  touch "$FAKE_PROJ/marker"
  run __script_channel__installed demo "$requirements"
  assert_output true
}

@test "script channel probe: a tool without a plugin is installed when a command of its name is on PATH" {
  reset_state
  run __script_channel__installed sh "$(@obj)"
  assert_output true
  run __script_channel__installed no-such-tool-anywhere "$(@obj)"
  assert_output false
}

@test "register_channel: registers install and uninstall functions" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }

  register_channel \
    --name "test-channel" \
    --installer test__install \
    --uninstaller test__uninstall

  assert_equal "$(@get "$resolver" '.channels["test-channel"].install_fn' '')" "test__install"
  assert_equal "$(@get "$resolver" '.channels["test-channel"].uninstall_fn' '')" "test__uninstall"
}

@test "register_channel: registers channel dependency metadata" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }

  register_channel \
    --name "test-channel" \
    --installer test__install \
    --uninstaller test__uninstall \
    --dependency "test-runtime" \
    --dependency-default '{"channel":"script","version":"1.0.0"}'

  assert_equal "$(@get "$resolver" '.channels["test-channel"].dependency' '')" "test-runtime"
  assert_equal "$(jq -c '.channels["test-channel"].dependency_default' <<< "$resolver")" '{"channel":"script","version":"1.0.0"}'
}

@test "register_channel: channel without dependency skips dependency fields" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }

  register_channel \
    --name "simple" \
    --installer test__install \
    --uninstaller test__uninstall

  [[ -z "$(@get "$resolver" '.channels["simple"].dependency' '')" ]]
}

@test "script channel: registers its probe, so tool_installed asks the library" {
  assert_equal "$(@get "$resolver" '.channels["script"].probe_fn' '')" "__script_channel__installed"
  assert_equal "$(@get "$resolver" '.channels["local"].probe_fn' '')" "__script_channel__installed"
}

@test "script channel: a decoy on PATH is not the pinned tool, so the library's answer wins" {
  reset_state
  mkdir -p "$FAKE_SHELLOPS/lib/faketool"
  cat > "$FAKE_SHELLOPS/lib/faketool/api.sh" <<'API'
faketool_installed() { printf 'false\n'; }
API
  decoy="$(mktemp -d)"
  printf '#!/bin/sh\n' > "$decoy/faketool"
  chmod +x "$decoy/faketool"
  PATH="$decoy:$PATH"

  run __script_channel__installed faketool "$(@obj '.version' 1.0.0)"
  assert_success
  assert_output "false"
  rm -rf "$decoy"
}

@test "script channel: the library's answer is the tool's, version and all" {
  reset_state
  mkdir -p "$FAKE_SHELLOPS/lib/faketool"
  cat > "$FAKE_SHELLOPS/lib/faketool/api.sh" <<'API'
faketool_installed() { [ "$1" = 1.0.0 ] && printf 'true\n' || printf 'false\n'; }
API

  run __script_channel__installed faketool "$(@obj '.version' 1.0.0)"
  assert_output "true"

  run __script_channel__installed faketool "$(@obj '.version' 2.0.0)"
  assert_output "false"
}

@test "script channel: a tool with no library falls back to PATH" {
  reset_state
  decoy="$(mktemp -d)"
  printf '#!/bin/sh\n' > "$decoy/libless"
  chmod +x "$decoy/libless"
  PATH="$decoy:$PATH"

  run __script_channel__installed libless "$(@obj '.version' 1.0.0)"
  assert_output "true"

  run __script_channel__installed absent-everywhere "$(@obj '.version' 1.0.0)"
  assert_output "false"
  rm -rf "$decoy"
}

@test "register_channel: records the activate function under every name" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }
  function test__activate() { :; }

  register_channel \
    --name "activated" \
    --name "activated-alias" \
    --installer test__install \
    --uninstaller test__uninstall \
    --activate test__activate

  assert_equal "$(@get "$resolver" '.channels["activated"].activate_fn' '')" "test__activate"
  assert_equal "$(@get "$resolver" '.channels["activated-alias"].activate_fn' '')" "test__activate"
}

@test "skip_installed: an installed tool is handed to its channel's activate, then skipped" {
  reset_state
  export ACTIVATED="$BATS_TEST_TMPDIR/activated"

  function test__install() { :; }
  function test__uninstall() { :; }
  function test__installed() { @true; }
  function test__activate() { printf '%s %s\n' "$1" "$(@get "$2" '.version')" > "$ACTIVATED"; }

  register_channel \
    --name "probed" \
    --installer test__install \
    --uninstaller test__uninstall \
    --probe test__installed \
    --activate test__activate
  resolver=$(@set "$resolver" '.registry."lib-tool"' "$(@obj '.channel' probed '.version' 1.0.0)")

  assert_equal "$(__tools_api__skip_installed lib-tool)" true
  assert_equal "$(cat "$ACTIVATED")" "lib-tool 1.0.0"
}

@test "script channel: activating a library-backed tool runs its installer, a libless one nothing" {
  reset_state
  export INSTALLED_MARK="$BATS_TEST_TMPDIR/installed"
  mkdir -p "$FAKE_SHELLOPS/lib/faketool" "$FAKE_PROJ/plugins/tools"
  cat > "$FAKE_SHELLOPS/lib/faketool/api.sh" <<'API'
faketool_installed() { @true; }
API
  printf 'touch "$INSTALLED_MARK"\n' > "$FAKE_PROJ/plugins/tools/faketool.installer.sh"
  requirements="$(@obj '.version' 1.0.0 '.installer_path' "$FAKE_PROJ/plugins/tools/faketool.installer.sh")"

  __script_channel__activate libless "$requirements"
  [[ ! -e "$INSTALLED_MARK" ]]

  __script_channel__activate faketool "$requirements"
  [[ -e "$INSTALLED_MARK" ]]
}

@test "register_channel: records the installed probe under every name" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }
  function test__installed() { @true; }

  register_channel \
    --name "probed" \
    --name "probed-alias" \
    --installer test__install \
    --uninstaller test__uninstall \
    --probe test__installed

  assert_equal "$(@get "$resolver" '.channels["probed"].probe_fn' '')" "test__installed"
  assert_equal "$(@get "$resolver" '.channels["probed-alias"].probe_fn' '')" "test__installed"
}

@test "register_channel: channel without a probe records none" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }

  register_channel \
    --name "simple" \
    --installer test__install \
    --uninstaller test__uninstall

  [[ -z "$(@get "$resolver" '.channels["simple"].probe_fn' '')" ]]
}

@test "tool_installed: asks the channel's probe, handing it the tool and its entry" {
  reset_state

  function test__install() { :; }
  function test__uninstall() { :; }
  function test__installed() { @succeeds [ "$1 $(@get "$2" '.version')" = "lib-tool 1.0.0" ]; }

  register_channel \
    --name "probed" \
    --installer test__install \
    --uninstaller test__uninstall \
    --probe test__installed
  resolver=$(@set "$resolver" '.registry."lib-tool"' "$(@obj '.channel' probed '.version' 1.0.0)")
  resolver=$(@set "$resolver" '.registry."other-tool"' "$(@obj '.channel' probed '.version' 1.0.0)")

  assert_equal "$(__tools_api__tool_installed lib-tool)" true
  assert_equal "$(__tools_api__tool_installed other-tool)" false
}

@test "tool_installed: a channel without a probe looks for the tool on PATH" {
  reset_state
  resolver=$(@set "$resolver" '.registry."sh"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")
  resolver=$(@set "$resolver" '.registry."no-such-tool-here"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")

  assert_equal "$(__tools_api__tool_installed sh)" true
  assert_equal "$(__tools_api__tool_installed no-such-tool-here)" false
}

@test "skip_installed: an installed tool is skipped, a missing one is not" {
  reset_state
  resolver=$(@set "$resolver" '.registry."sh"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")
  resolver=$(@set "$resolver" '.registry."no-such-tool-here"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")

  assert_equal "$(__tools_api__skip_installed sh)" true
  assert_equal "$(__tools_api__skip_installed no-such-tool-here)" false
}

@test "skip_installed: --force and a variant override never skip" {
  reset_state
  resolver=$(@set "$resolver" '.registry."sh"' "$(@obj '.channel' cargo-install '.version' 1.0.0 '.override' nightly)")
  assert_equal "$(__tools_api__skip_installed sh)" false

  resolver=$(@set "$resolver" '.registry."sh"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")
  __tools_api__FLAG_FORCE=true
  assert_equal "$(__tools_api__skip_installed sh)" false
}

@test "skip_not_installed: a missing tool is skipped, an installed one is not" {
  reset_state
  resolver=$(@set "$resolver" '.registry."sh"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")
  resolver=$(@set "$resolver" '.registry."no-such-tool-here"' "$(@obj '.channel' cargo-install '.version' 1.0.0)")

  assert_equal "$(__tools_api__skip_not_installed no-such-tool-here)" true
  assert_equal "$(__tools_api__skip_not_installed sh)" false
}

@test "inject_channel_dependencies: an npm tool needs the node the lock pins" {
  reset_state

  write_lockfile "$FAKE_SHELLOPS" '{
    "script": {
      "node": { "version": "24.20.0" }
    }
  }'
  write_lockfile "$FAKE_PROJ" '{
    "npm": {
      "puppeteer-core": { "version": "25.9.0" }
    }
  }'

  __tools_api__parse_manifest
  __tools_api__inject_channel_dependencies

  assert_equal "$(@get "$resolver" '.registry."node".version')" "24.20.0"
  assert_equal "$(@join "$(@get "$resolver" '.registry."puppeteer-core".needs')" ",")" "node"
}

@test "inject_channel_dependencies: an npm tool with no node in any lock is refused by name" {
  reset_state

  write_lockfile "$FAKE_PROJ" '{
    "npm": {
      "puppeteer-core": { "version": "25.9.0" }
    }
  }'

  __tools_api__parse_manifest
  # Names the missing node and fails; the need it recorded is what matters here.
  __tools_api__inject_channel_dependencies 2>/dev/null || true

  run __tools_api__resolve_order "$(@get "$resolver" '.registry')"
  assert_failure
  assert_output --partial "'puppeteer-core' needs 'node'"
}

# A package of the given version under an npm tool's home, as npm leaves it.
#
# args:
#   $1  The tool
#   $2  The package
#   $3  The version
npm_fixture() {
  mkdir -p "$NODE_PACKAGES_HOME/$1/node_modules/$2"
  @obj '.name' "$2" '.version' "$3" > "$NODE_PACKAGES_HOME/$1/node_modules/$2/package.json"
}

stub_npm() {
  function command() { return 0; }
  function npm() { echo "ran npm $*"; }
  export -f command npm
}

@test "npm channel: installs the pinned package under the tool's home" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  run __npm_channel__install puppeteer-core "$(@obj '.version' 25.9.0)"
  assert_success
  assert_output --partial "ran npm install --prefix $NODE_PACKAGES_HOME/puppeteer-core"
  assert_output --partial "puppeteer-core@25.9.0"
}

@test "npm channel: honours a package name override" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  run __npm_channel__install tsc "$(@obj '.version' 5.9.2 '.pkg' typescript)"
  assert_success
  assert_output --partial "--prefix $NODE_PACKAGES_HOME/tsc"
  assert_output --partial "typescript@5.9.2"
}

@test "npm channel: a bin is shimmed onto PATH under the tool's name" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  stub_npm

  __npm_channel__install vercel "$(@obj '.version' 59.10.0 '.bin' dist/vc.js)"

  [ -x "$NODE_PACKAGES_HOME/vercel/bin/vercel" ]
  grep -qF "node_modules/vercel/dist/vc.js" "$NODE_PACKAGES_HOME/vercel/bin/vercel"
  run ! grep -qF "$NODE_PACKAGES_HOME" "$NODE_PACKAGES_HOME/vercel/bin/vercel"
  grep -qF "$NODE_PACKAGES_HOME/vercel/bin" "$PROJ/.ops/cache/env.sh"
}

@test "npm channel: a library gets no shim" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  __npm_channel__install puppeteer-core "$(@obj '.version' 25.9.0)"

  [ ! -e "$NODE_PACKAGES_HOME/puppeteer-core/bin" ]
}

@test "npm channel: the probe is true for the pinned version and false otherwise" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  entry="$(@obj '.version' 25.9.0)"

  assert_equal "$(__npm_channel__installed puppeteer-core "$entry")" false
  npm_fixture puppeteer-core puppeteer-core 24.0.0
  assert_equal "$(__npm_channel__installed puppeteer-core "$entry")" false
  npm_fixture puppeteer-core puppeteer-core 25.9.0
  assert_equal "$(__npm_channel__installed puppeteer-core "$entry")" true
}

@test "npm channel: the probe reads the package the entry names" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  npm_fixture tsc typescript 5.9.2

  assert_equal "$(__npm_channel__installed tsc "$(@obj '.version' 5.9.2 '.pkg' typescript)")" true
}

@test "npm channel: uninstall removes the tool's home" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  npm_fixture puppeteer-core puppeteer-core 25.9.0

  run __npm_channel__uninstall puppeteer-core "$(@obj '.version' 25.9.0)"
  assert_success
  [ ! -d "$NODE_PACKAGES_HOME/puppeteer-core" ]
}

@test "check: an npm library with nothing on PATH shows installed once its version is there" {
  reset_state
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  write_lockfile "$FAKE_PROJ" '{
    "npm": {
      "puppeteer-core": { "version": "25.9.0" }
    }
  }'
  __tools_api__parse_manifest

  run tools_check "$(@arr puppeteer-core)"
  assert_success
  assert_line --partial "✗"

  npm_fixture puppeteer-core puppeteer-core 25.9.0
  run tools_check "$(@arr puppeteer-core)"
  assert_success
  assert_line --partial "✓"
  assert_line --partial "puppeteer-core"
}

@test "install: an npm library already at its pinned version is skipped" {
  reset_state
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  write_lockfile "$FAKE_PROJ" '{
    "npm": {
      "puppeteer-core": { "version": "25.9.0" }
    }
  }'
  __tools_api__parse_manifest
  npm_fixture puppeteer-core puppeteer-core 25.9.0
  stub_npm

  run __tools_api__install_tool "$(@wrap puppeteer-core)"
  assert_success
  assert_output --partial "already installed, skipping"
  refute_output --partial "ran npm"
}

@test "cargo_binstall: installs the pinned version of the crate" {
  function cargo() { echo "cargo $*"; }

  run __cargo_binstall__install cargo-tarpaulin "$(@obj '.version' '0.35.4')"
  assert_success
  assert_output --partial "cargo-tarpaulin@0.35.4"
}

@test "cargo_binstall: targets musl when the entry asks for it" {
  function cargo() { echo "cargo $*"; }

  run __cargo_binstall__install cargo-tarpaulin "$(@obj \
    '.version' '0.35.4' \
    '.musl'    "$(@true)"
  )"
  assert_success
  assert_output --partial "--target $(uname -m)-unknown-linux-musl"
}

@test "cargo_binstall: leaves the target alone by default" {
  function cargo() { echo "cargo $*"; }

  run __cargo_binstall__install cargo-audit "$(@obj '.version' '0.22.2')"
  assert_success
  refute_output --partial "--target"
}

@test "cargo_binstall: leaves the target alone when musl is false" {
  function cargo() { echo "cargo $*"; }

  run __cargo_binstall__install cargo-audit "$(@obj \
    '.version' '0.22.2' \
    '.musl'    "$(@false)"
  )"
  assert_success
  refute_output --partial "--target"
}

@test "cargo_binstall: keeps explicit args alongside the musl target" {
  function cargo() { echo "cargo $*"; }

  run __cargo_binstall__install cargo-fuzz "$(@obj \
    '.version' '0.13.2' \
    '.args'    '--disable-strategies compile' \
    '.musl'    "$(@true)"
  )"
  assert_success
  assert_output --partial "--disable-strategies compile"
  assert_output --partial "--target $(uname -m)-unknown-linux-musl"
}

@test "cargo_binstall: honours a crate name override" {
  function cargo() { echo "cargo $*"; }

  run __cargo_binstall__install some-binary "$(@obj \
    '.version' '1.2.3' \
    '.crate'   'some-crate'
  )"
  assert_success
  assert_output --partial "some-crate@1.2.3"
}

@test "shell_rc: appends line when interactive and accepted" {
  reset_state
  source "$REAL_SHELLOPS_DIR/lib/shell_rc/api.sh"

  export HOME="$FAKE_PROJ/home"
  export SHELL="/bin/bash"
  mkdir -p "$HOME"

  function __shell_rc__is_interactive() { @true; }

  shell_rc_offer_line \
    "Go to your PATH" \
    'export PATH="/usr/local/go/bin:$PATH"' <<< $'y\n'

  assert_equal "$(<"$HOME/.bashrc")" 'export PATH="/usr/local/go/bin:$PATH"'
}

@test "shell_rc: warns without editing in non-interactive shells" {
  reset_state
  source "$REAL_SHELLOPS_DIR/lib/shell_rc/api.sh"

  export HOME="$FAKE_PROJ/home"
  export SHELL="/bin/bash"
  mkdir -p "$HOME"

  function __shell_rc__is_interactive() { @false; }

  run shell_rc_offer_line \
    "Go to your PATH" \
    'export PATH="/usr/local/go/bin:$PATH"'

  assert_success
  [[ ! -f "$HOME/.bashrc" ]]
  assert_output --partial 'export PATH="/usr/local/go/bin:$PATH"'
}

@test "shell_rc: skips when line already exists" {
  reset_state
  source "$REAL_SHELLOPS_DIR/lib/shell_rc/api.sh"

  export HOME="$FAKE_PROJ/home"
  export SHELL="/bin/bash"
  mkdir -p "$HOME"
  printf '%s\n' 'export PATH="/usr/local/go/bin:$PATH"' > "$HOME/.bashrc"

  function __shell_rc__is_interactive() { @true; }

  shell_rc_offer_line \
    "Go to your PATH" \
    'export PATH="/usr/local/go/bin:$PATH"' <<< $'y\n'

  assert_equal "$(wc -l < "$HOME/.bashrc" | tr -d ' ')" "1"
}

@test "go-install channel: records the GOPATH bin dir for warm runs" {
  PROJ="$BATS_TEST_TMPDIR/proj"
  export GOPATH="$BATS_TEST_TMPDIR/gopath"
  mkdir -p "$PROJ"
  stub_go

  register_channel() { :; }
  source "$SHELLOPS_DIR/plugins/channels/go-install.channel.sh"
  __go_install__install sometool "$(@obj '.version' 1.0.0 '.pkg' example.com/sometool)"

  grep -qF "$BATS_TEST_TMPDIR/gopath/bin" "$PROJ/.ops/cache/env.sh"
}

@test "go-install channel: defaults GOPATH under the tools home" {
  PROJ="$BATS_TEST_TMPDIR/proj"
  unset GOPATH
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  mkdir -p "$PROJ"
  stub_go

  register_channel() { :; }
  source "$SHELLOPS_DIR/plugins/channels/go-install.channel.sh"
  __go_install__install sometool "$(@obj '.version' 1.0.0 '.pkg' example.com/sometool)"

  grep -qF "$BATS_TEST_TMPDIR/tools/go/bin" "$PROJ/.ops/cache/env.sh"
}

@test "cache-coverage-check: names an uncached PATH entry, stays exit 0" {
  PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ/.ops/cache"
  cat > "$PROJ/.ops/cache/env.sh" <<ENV
# header
export PATH="$PROJ/.ops/cache/tools/zig/zig-1:\$PATH"
export PATH="/root/.cargo/bin:\$PATH"
ENV
  PROJ="$PROJ" run "$SHELLOPS_DIR/.scripts/cache-coverage-check"
  assert_success
  assert_output --partial "/root/.cargo/bin"
  refute_output --partial "tools/zig"
}

@test "cache-coverage-check: counts an entry spelled from \${PROJ} as cached" {
  PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ/.ops/cache"
  cat > "$PROJ/.ops/cache/env.sh" <<'ENV'
# header
export PATH="${PROJ}/.ops/cache/tools/fnm:$PATH"
export CARGO_HOME="${PROJ}/.ops/cache/tools/cargo"
ENV
  PROJ="$PROJ" run "$SHELLOPS_DIR/.scripts/cache-coverage-check"
  assert_success
  [ -z "$output" ]
}

@test "cache-coverage-check: silent when everything is cached or absent" {
  PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  PROJ="$PROJ" run "$SHELLOPS_DIR/.scripts/cache-coverage-check"
  assert_success
  [ -z "$output" ]
}

@test "bootstrap: without jq, installs the version the locks pin and starts the run over" {
  reset_state
  write_lockfile "$FAKE_SHELLOPS" '{"system":{"jq":{"version":"1.6"}}}'
  write_lockfile "$FAKE_PROJ" '{"system":{"jq":{"version":"1.7.1"}}}'
  system_packages_install() { printf '%s %s\n' "$1" "$2" > "$FAKE_PROJ/installed"; }
  __tools_api__start_over() { printf '%s\n' "$*" > "$FAKE_PROJ/restarted"; }

  __structs__BACKEND="awk"
  run __tools_api__bootstrap_jq --check
  __structs__BACKEND="jq"
  assert_success
  assert_equal "$(cat "$FAKE_PROJ/installed")" "jq 1.7.1"
  assert_equal "$(cat "$FAKE_PROJ/restarted")" "--check"
}

@test "bootstrap: with the jq backend loaded, nothing is installed and the run goes on" {
  reset_state
  system_packages_install() { printf 'ran\n' > "$FAKE_PROJ/installed"; }

  run __tools_api__bootstrap_jq --check
  assert_success
  [ ! -f "$FAKE_PROJ/installed" ]
}

@test "bootstrap: a restart that still has no jq fails instead of restarting again" {
  reset_state
  system_packages_install() { printf 'ran\n' > "$FAKE_PROJ/installed"; }

  export SHELLOPS_INSTALL_BOOTSTRAPPED=1
  __structs__BACKEND="awk"
  run __tools_api__bootstrap_jq --check
  __structs__BACKEND="jq"
  unset SHELLOPS_INSTALL_BOOTSTRAPPED
  assert_failure
  assert_output --partial "jq is still missing"
  [ ! -f "$FAKE_PROJ/installed" ]
}
