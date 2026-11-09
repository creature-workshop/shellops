#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash
  REAL_SHELLOPS_DIR="$SHELLOPS_DIR"
  source "$SHELLOPS_DIR/cli/install"
  import "$SHELLOPS_DIR/lib/toolchain/fixtures.sh"

  @obj resolver \
    '.registry' '{}' \
    '.order'    '[]' \
    '.channels' '{}' \
    '.tools'    '[]'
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
  @set resolver "$resolver" \
    '.registry' '{}' \
    '.order'    '[]' \
    '.tools'    '[]'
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
  @get channel "$resolver" '.registry."mytool".channel'
  @get version "$resolver" '.registry."mytool".version'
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
  @get channel "$resolver" '.registry."shared-tool".channel'
  @get version "$resolver" '.registry."shared-tool".version'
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

  @get at1 "$resolver" '.registry."shared-tool".channel'
  assert_equal "$at1" "cargo-install"
  @get at2 "$resolver" '.registry."proj-tool".channel'
  assert_equal "$at2" "go-install"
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

  @get at3 "$resolver" '.registry."mytool".version'
  assert_equal "$at3" "2.5.0"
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

  @get at4 "$resolver" '.registry."mytool".channel'
  assert_equal "$at4" "cargo-install"
}

@test "parse_manifest: errors when no tools declaration exists anywhere" {
  reset_state

  run __tools_api__parse_manifest
  assert_failure
  assert_output --partial "No tools declaration found"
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
  @get count "$resolver" '.registry|length'
  assert_equal "$count" "1"
  @get at5 "$resolver" '.registry."self-tool".version'
  assert_equal "$at5" "1.0.0"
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

  @get at6 "$resolver" '.registry."proj-tool".version'
  assert_equal "$at6" "1.0.0"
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

  @get at7 "$resolver" '.registry."linter".channel'
  assert_equal "$at7" "local"
  @get at8 "$resolver" '.registry."formatter".channel'
  assert_equal "$at8" "cargo-install"
  @get at9 "$resolver" '.registry."absorber".channel'
  assert_equal "$at9" "cargo-install"

  local count
  @get count "$resolver" '.registry|length'
  assert_equal "$count" "3"
}

@test "add_needs: registers what the declared deployment targets run, and a program the declaration does not pin is an unknown tool" {
  reset_state
  write_lockfile "$FAKE_SHELLOPS" '{}'
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "vercel": { "version": "59.10.0" }
    }
  }'
  __tools_api__parse_manifest
  export SHELLOPS_DIR="$REAL_SHELLOPS_DIR"
  export SHELLOPS_DEPLOY_TARGET=vercel

  __tools_api__add_needs deployment
  assert_equal "$(jq -c '.tools' <<< "$resolver")" '["vercel"]'

  reset_state
  write_lockfile "$FAKE_SHELLOPS" '{}'
  write_lockfile "$FAKE_PROJ" '{}'
  __tools_api__parse_manifest
  export SHELLOPS_DIR="$REAL_SHELLOPS_DIR"

  run __tools_api__add_needs deployment
  assert_failure
  assert_output --partial "Unknown tool: vercel"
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

  @get at10 "$resolver" '.registry."rustup".channel'
  assert_equal "$at10" "script"
  @get at11 "$resolver" '.registry."rustup".version'
  assert_equal "$at11" "1.28.2"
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
  @get at12 "$resolver" '.registry'
  order=$(__tools_api__resolve_order "$at12")
  @set resolver "$resolver" '.order' "$order"

  @get at13 "$resolver" '.registry."cargo-binstall".channel'
  assert_equal "$at13" "cargo-install"
  @get at14 "$resolver" '.registry."cargo-binstall".version'
  assert_equal "$at14" "1.18.0"
  assert_equal "$(jq -c '.registry."cargo-binstall".needs' <<< "$resolver")" '["rustup"]'
  assert_equal "$(jq -c '.registry."eza".needs' <<< "$resolver")" '["cargo-binstall"]'
  @get at15 "$resolver" '.order[0]'
  assert_equal "$at15" "build-essential"
  @get at16 "$resolver" '.order[1]'
  assert_equal "$at16" "rustup"
  @get at17 "$resolver" '.order[2]'
  assert_equal "$at17" "cargo-binstall"
  @get at18 "$resolver" '.order[3]'
  assert_equal "$at18" "eza"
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

  @get at19 "$resolver" '.registry."go".channel'
  assert_equal "$at19" "script"
  @get at20 "$resolver" '.registry."go".version'
  assert_equal "$at20" "1.25.5"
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

  @get at21 "$resolver" '.registry."cargo-binstall".version'
  assert_equal "$at21" "9.9.9"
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

  @get at22 "$resolver" '.registry."mytool".installer_path'
  assert_equal \
    "$at22" \
    "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  @get at23 "$resolver" '.registry."mytool".uninstaller_path'
  assert_equal \
    "$at23" \
    "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh"
}

# The demo tool plugin, loaded from a copied-in path the way lib's are.
load_demo_plugin() {
  cp "$TEST_DIR/fixtures/toolchain/demo.tool.op.sh" "$BATS_TEST_TMPDIR/"
  toolchain__tool__load_all "$BATS_TEST_TMPDIR"
}

@test "register_script_paths: a script channel tool a plugin provisions needs no scripts" {
  reset_state
  load_demo_plugin
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "demo": { "version": "1.0.0" }
    }
  }'
  __tools_api__parse_manifest

  run __tools_api__register_script_paths
  assert_success
  __tools_api__register_script_paths
  @get at24 "$resolver" '.registry."demo".installer_path'
  assert_equal "$at24" null
}

@test "register_script_paths: a project's tool plugin answering no install still needs the script pair" {
  reset_state
  @tool.measured() {
    @summary() { printf 'measured\n'; }
  }
  toolchain__tool__load measured
  write_lockfile "$FAKE_PROJ" '{
    "script": {
      "measured": { "version": "1.0.0" }
    }
  }'
  __tools_api__parse_manifest

  run __tools_api__register_script_paths
  assert_failure
  assert_output --partial "script tool 'measured' is missing a .installer.sh"
}

@test "load_tool_plugins: the project's tool plugins join shellops' own from its tools directory" {
  reset_state
  __tools_api__plugins_dir="$FAKE_PROJ/plugins/tool-plugins"
  mkdir -p "$__tools_api__plugins_dir"
  cp "$TEST_DIR/fixtures/toolchain/demo.tool.op.sh" "$__tools_api__plugins_dir/"

  __tools_api__load_tool_plugins

  assert_equal "$(toolchain__tool__registered demo)" true
  assert_equal "$(toolchain__tool__answers demo install)" true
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

  @obj at25 '.installer_path' "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  run __toolchain__script_channel__install mytool "$at25"
  assert_success
  assert_output "ran mytool.installer.sh"
}

@test "script channel: an installer that fails fails the install" {
  reset_state
  write_tool_script mytool.installer.sh 3

  @obj at26 '.installer_path' "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  run __toolchain__script_channel__install mytool "$at26"
  assert_failure 3
  assert_output "ran mytool.installer.sh"
}

@test "script channel: an uninstaller that succeeds uninstalls quietly" {
  reset_state
  write_tool_script mytool.uninstaller.sh 0

  @obj at27 '.uninstaller_path' "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh"
  run __toolchain__script_channel__uninstall mytool "$at27"
  assert_success
  assert_output "ran mytool.uninstaller.sh"
}

@test "script channel: an uninstaller that fails fails the uninstall" {
  reset_state
  write_tool_script mytool.uninstaller.sh 1

  @obj at28 '.uninstaller_path' "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh"
  run __toolchain__script_channel__uninstall mytool "$at28"
  assert_failure
}

@test "script channel: a tool with a plugin is provisioned by the plugin, not a script" {
  reset_state
  load_demo_plugin
  @obj requirements '.version' 1.2.3 '.marker' "$FAKE_PROJ/marker"

  run __toolchain__script_channel__install demo "$requirements"
  assert_success
  assert_output "installed demo 1.2.3"

  run __toolchain__script_channel__uninstall demo "$requirements"
  assert_success
  assert_output "uninstalled demo 1.2.3"
}

@test "script channel probe: a plugin answering installed judges its tool" {
  reset_state
  load_demo_plugin
  @obj requirements '.version' 1.2.3 '.marker' "$FAKE_PROJ/marker"

  run __toolchain__script_channel__installed demo "$requirements"
  assert_output false
  touch "$FAKE_PROJ/marker"
  run __toolchain__script_channel__installed demo "$requirements"
  assert_output true
}

@test "script channel probe: a tool without a plugin is installed when a command of its name is on PATH" {
  reset_state
  @obj at29
  run __toolchain__script_channel__installed sh "$at29"
  assert_output true
  @obj at30
  run __toolchain__script_channel__installed no-such-tool-anywhere "$at30"
  assert_output false
}

@test "script channel: a decoy on PATH is not the pinned tool, so the library's answer wins" {
  reset_state
  toolchain__fixture_tool_library "$FAKE_SHELLOPS" faketool <<'API'
faketool__installed() { printf 'false\n'; }
API
  decoy="$(mktemp -d)"
  printf '#!/bin/sh\n' > "$decoy/faketool"
  chmod +x "$decoy/faketool"
  PATH="$decoy:$PATH"

  @obj at31 '.version' 1.0.0
  run __toolchain__script_channel__installed faketool "$at31"
  assert_success
  assert_output "false"
  rm -rf "$decoy"
}

@test "script channel: the library's answer is the tool's, version and all" {
  reset_state
  toolchain__fixture_tool_library "$FAKE_SHELLOPS" faketool <<'API'
faketool__installed() { [ "$1" = 1.0.0 ] && printf 'true\n' || printf 'false\n'; }
API

  @obj at32 '.version' 1.0.0
  run __toolchain__script_channel__installed faketool "$at32"
  assert_output "true"

  @obj at33 '.version' 2.0.0
  run __toolchain__script_channel__installed faketool "$at33"
  assert_output "false"
}

@test "script channel: the library's predicate reads what else the tool pins from the requirements" {
  reset_state
  toolchain__fixture_tool_library "$FAKE_SHELLOPS" faketool <<'API'
faketool__installed() { @get __faketool__installed__get_1 "$2" '.toolchain' ''; [ "$__faketool__installed__get_1" = 1.95.0 ] && printf 'true\n' || printf 'false\n'; }
API

  @obj at34 '.version' 1.0.0 '.toolchain' 1.95.0
  run __toolchain__script_channel__installed faketool "$at34"
  assert_output "true"

  @obj at35 '.version' 1.0.0 '.toolchain' nightly
  run __toolchain__script_channel__installed faketool "$at35"
  assert_output "false"
}

@test "script channel: a tool with no library falls back to PATH" {
  reset_state
  decoy="$(mktemp -d)"
  printf '#!/bin/sh\n' > "$decoy/libless"
  chmod +x "$decoy/libless"
  PATH="$decoy:$PATH"

  @obj at36 '.version' 1.0.0
  run __toolchain__script_channel__installed libless "$at36"
  assert_output "true"

  @obj at37 '.version' 1.0.0
  run __toolchain__script_channel__installed absent-everywhere "$at37"
  assert_output "false"
  rm -rf "$decoy"
}

@test "script channel: activating a library-backed tool runs its installer, a libless one nothing" {
  reset_state
  export INSTALLED_MARK="$BATS_TEST_TMPDIR/installed"
  mkdir -p "$FAKE_PROJ/plugins/tools"
  toolchain__fixture_tool_library "$FAKE_SHELLOPS" faketool <<'API'
faketool__installed() { @true __faketool__installed__out; println "$__faketool__installed__out"; }
API
  printf 'touch "$INSTALLED_MARK"\n' > "$FAKE_PROJ/plugins/tools/faketool.installer.sh"
  @obj requirements '.version' 1.0.0 '.installer_path' "$FAKE_PROJ/plugins/tools/faketool.installer.sh"

  __toolchain__script_channel__activate libless "$requirements"
  [[ ! -e "$INSTALLED_MARK" ]]

  __toolchain__script_channel__activate faketool "$requirements"
  [[ -e "$INSTALLED_MARK" ]]
}

# The demo channel plugin, loaded from a copied-in path the way a project's are.
load_demo_channel() {
  cp "$TEST_DIR/fixtures/toolchain/demo.channel.op.sh" "$BATS_TEST_TMPDIR/"
  toolchain__channel__load_all "$BATS_TEST_TMPDIR"
}

@test "load_channels: the project's channels join shellops' own, and the resolver records what each obliges" {
  reset_state
  mkdir -p "$FAKE_PROJ/plugins/channels"
  cp "$TEST_DIR/fixtures/toolchain/demo.channel.op.sh" "$FAKE_PROJ/plugins/channels/"

  __tools_api__load_channels

  assert_equal "$(toolchain__channel__known demo-alias)" true
  @get at38 "$resolver" '.channels.demo.dependency'
  assert_equal "$at38" demo-dep
  @get at39 "$resolver" '.channels."cargo-install".dependency'
  assert_equal "$at39" rustup
  @get at40 "$resolver" '.channels."cargo-install".dependency_default.version'
  assert_equal "$at40" 1.28.2
}

@test "tool_installed: asks the channel's probe, handing it the tool and its entry, by name or alias" {
  reset_state
  load_demo_channel
  @obj at41 '.channel' demo '.version' 1.0.0 '.marker' "$FAKE_PROJ/lib-tool"
  @set resolver "$resolver" '.registry."lib-tool"' "$at41"
  @obj at42 '.channel' demo-alias '.version' 1.0.0 '.marker' "$FAKE_PROJ/other-tool"
  @set resolver "$resolver" '.registry."other-tool"' "$at42"

  assert_equal "$(__tools_api__tool_installed lib-tool)" false
  touch "$FAKE_PROJ/lib-tool"
  assert_equal "$(__tools_api__tool_installed lib-tool)" true
  assert_equal "$(__tools_api__tool_installed other-tool)" false
}

@test "skip_installed: an installed tool is handed to its channel's activate, then skipped" {
  reset_state
  load_demo_channel
  touch "$FAKE_PROJ/lib-tool"
  @obj at43 '.channel' demo-alias '.version' 1.0.0 '.marker' "$FAKE_PROJ/lib-tool"
  @set resolver "$resolver" '.registry."lib-tool"' "$at43"

  run __tools_api__skip_installed lib-tool
  assert_success
  assert_line "activated lib-tool 1.0.0"
  assert_line true
}

@test "dispatch_tool: a tool whose channel no plugin carries is refused by that name" {
  reset_state
  @obj at44 '.channel' nowhere '.version' 1.0.0
  @set resolver "$resolver" '.registry."odd"' "$at44"

  @wrap at45 odd
  run __tools_api__dispatch_tool "$at45" toolchain__channel__install_tool install __tools_api__skip_installed
  assert_failure
  assert_output --partial "No channel registered as 'nowhere' for odd"
}

@test "dispatch_tool: an install through a channel whose own tool is missing is refused with the install to run" {
  reset_state
  load_demo_channel
  @obj at46 '.channel' demo '.version' 1.0.0 '.marker' "$FAKE_PROJ/mytool"
  @set resolver "$resolver" '.registry."mytool"' "$at46"

  @wrap at47 mytool
  run __tools_api__dispatch_tool "$at47" toolchain__channel__install_tool install __tools_api__skip_installed
  assert_failure
  assert_output --partial "channel demo needs demo-dep; install with ops install demo-dep"
  [ ! -f "$FAKE_PROJ/mytool" ]
}

@test "tool_installed: a channel without a probe looks for the tool on PATH" {
  reset_state
  @obj at48 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$at48"
  @obj at49 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."no-such-tool-here"' "$at49"

  assert_equal "$(__tools_api__tool_installed sh)" true
  assert_equal "$(__tools_api__tool_installed no-such-tool-here)" false
}

@test "skip_installed: an installed tool is skipped, a missing one is not" {
  reset_state
  @obj at50 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$at50"
  @obj at51 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."no-such-tool-here"' "$at51"

  assert_equal "$(__tools_api__skip_installed sh)" true
  assert_equal "$(__tools_api__skip_installed no-such-tool-here)" false
}

@test "skip_installed: --force and a variant override never skip" {
  reset_state
  @obj at52 '.channel' cargo-install '.version' 1.0.0 '.override' nightly
  @set resolver "$resolver" '.registry."sh"' "$at52"
  assert_equal "$(__tools_api__skip_installed sh)" false

  @obj at53 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$at53"
  __tools_api__FLAG_FORCE=true
  assert_equal "$(__tools_api__skip_installed sh)" false
}

@test "skip_not_installed: a missing tool is skipped, an installed one is not" {
  reset_state
  @obj at54 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$at54"
  @obj at55 '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."no-such-tool-here"' "$at55"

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

  @get at56 "$resolver" '.registry."node".version'
  assert_equal "$at56" "24.20.0"
  @get at57 "$resolver" '.registry."puppeteer-core".needs'
  @join at58 "$at57" ","
  assert_equal "$at58" "node"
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

  @get at59 "$resolver" '.registry'
  run __tools_api__resolve_order "$at59"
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
  @obj __npm_fixture__out '.name' "$2" '.version' "$3"
  println "$__npm_fixture__out" > "$NODE_PACKAGES_HOME/$1/node_modules/$2/package.json"
}

stub_npm() {
  function command() { return 0; }
  function npm() { echo "ran npm $*"; }
  export -f command npm
}

@test "npm channel: installs the pinned package under the tool's home" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  @obj at60 '.version' 25.9.0
  run __node__npm_channel__install puppeteer-core "$at60"
  assert_success
  assert_output --partial "ran npm install --prefix $NODE_PACKAGES_HOME/puppeteer-core"
  assert_output --partial "puppeteer-core@25.9.0"
}

@test "npm channel: honours a package name override" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  @obj at61 '.version' 5.9.2 '.pkg' typescript
  run __node__npm_channel__install tsc "$at61"
  assert_success
  assert_output --partial "--prefix $NODE_PACKAGES_HOME/tsc"
  assert_output --partial "typescript@5.9.2"
}

@test "npm channel: a bin is shimmed onto PATH under the tool's name" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  stub_npm

  @obj at62 '.version' 59.10.0 '.bin' dist/vc.js
  __node__npm_channel__install vercel "$at62"

  [ -x "$NODE_PACKAGES_HOME/vercel/bin/vercel" ]
  grep -qF "node_modules/vercel/dist/vc.js" "$NODE_PACKAGES_HOME/vercel/bin/vercel"
  run ! grep -qF "$NODE_PACKAGES_HOME" "$NODE_PACKAGES_HOME/vercel/bin/vercel"
  grep -qF "$NODE_PACKAGES_HOME/vercel/bin" "$PROJ/.ops/cache/env.sh"
}

@test "npm channel: a library gets no shim" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  @obj at63 '.version' 25.9.0
  __node__npm_channel__install puppeteer-core "$at63"

  [ ! -e "$NODE_PACKAGES_HOME/puppeteer-core/bin" ]
}

@test "npm channel: the probe is true for the pinned version and false otherwise" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  @obj entry '.version' 25.9.0

  assert_equal "$(__node__npm_channel__installed puppeteer-core "$entry")" false
  npm_fixture puppeteer-core puppeteer-core 24.0.0
  assert_equal "$(__node__npm_channel__installed puppeteer-core "$entry")" false
  npm_fixture puppeteer-core puppeteer-core 25.9.0
  assert_equal "$(__node__npm_channel__installed puppeteer-core "$entry")" true
}

@test "npm channel: the probe reads the package the entry names" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  npm_fixture tsc typescript 5.9.2

  @obj at64 '.version' 5.9.2 '.pkg' typescript
  assert_equal "$(__node__npm_channel__installed tsc "$at64")" true
}

@test "npm channel: uninstall removes the tool's home" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  npm_fixture puppeteer-core puppeteer-core 25.9.0

  @obj at65 '.version' 25.9.0
  run __node__npm_channel__uninstall puppeteer-core "$at65"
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

  @arr at66 puppeteer-core
  run tools_check "$at66"
  assert_success
  assert_line --partial "✗"

  npm_fixture puppeteer-core puppeteer-core 25.9.0
  @arr at67 puppeteer-core
  run tools_check "$at67"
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

  @wrap at68 puppeteer-core
  run __tools_api__install_tool "$at68"
  assert_success
  assert_output --partial "already installed, skipping"
  refute_output --partial "ran npm"
}

@test "cargo_binstall: installs the pinned version of the crate" {
  function cargo() { echo "cargo $*"; }

  @obj at69 '.version' '0.35.4'
  run __cargo__binstall__install cargo-tarpaulin "$at69"
  assert_success
  assert_output --partial "cargo-tarpaulin@0.35.4"
}

@test "cargo_binstall: targets musl when the entry asks for it" {
  function cargo() { echo "cargo $*"; }

  @true at70
  @obj at71 \
    '.version' '0.35.4' \
    '.musl'    "$at70"
  run __cargo__binstall__install cargo-tarpaulin "$at71"
  assert_success
  assert_output --partial "--target $(uname -m)-unknown-linux-musl"
}

@test "cargo_binstall: leaves the target alone by default" {
  function cargo() { echo "cargo $*"; }

  @obj at72 '.version' '0.22.2'
  run __cargo__binstall__install cargo-audit "$at72"
  assert_success
  refute_output --partial "--target"
}

@test "cargo_binstall: leaves the target alone when musl is false" {
  function cargo() { echo "cargo $*"; }

  @false at73
  @obj at74 \
    '.version' '0.22.2' \
    '.musl'    "$at73"
  run __cargo__binstall__install cargo-audit "$at74"
  assert_success
  refute_output --partial "--target"
}

@test "cargo_binstall: keeps explicit args alongside the musl target" {
  function cargo() { echo "cargo $*"; }

  @true at75
  @obj at76 \
    '.version' '0.13.2' \
    '.args'    '--disable-strategies compile' \
    '.musl'    "$at75"
  run __cargo__binstall__install cargo-fuzz "$at76"
  assert_success
  assert_output --partial "--disable-strategies compile"
  assert_output --partial "--target $(uname -m)-unknown-linux-musl"
}

@test "cargo_binstall: honours a crate name override" {
  function cargo() { echo "cargo $*"; }

  @obj at77 \
    '.version' '1.2.3' \
    '.crate'   'some-crate'
  run __cargo__binstall__install some-binary "$at77"
  assert_success
  assert_output --partial "some-crate@1.2.3"
}

@test "shell_rc: appends line when interactive and accepted" {
  reset_state
  source "$REAL_SHELLOPS_DIR/lib/shell_rc/api.sh"

  export HOME="$FAKE_PROJ/home"
  export SHELL="/bin/bash"
  mkdir -p "$HOME"

  function __shell_rc__is_interactive() { @true __shell_rc__is_interactive__out; println "$__shell_rc__is_interactive__out"; }

  shell_rc__offer_line \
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

  function __shell_rc__is_interactive() { @false __shell_rc__is_interactive__out; println "$__shell_rc__is_interactive__out"; }

  run shell_rc__offer_line \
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

  function __shell_rc__is_interactive() { @true __shell_rc__is_interactive__out; println "$__shell_rc__is_interactive__out"; }

  shell_rc__offer_line \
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
  source "$SHELLOPS_DIR/lib/golang/go-install.channel.op.sh"
  @obj at78 '.version' 1.0.0 '.pkg' example.com/sometool
  __golang__install__install sometool "$at78"

  grep -qF "$BATS_TEST_TMPDIR/gopath/bin" "$PROJ/.ops/cache/env.sh"
}

@test "go-install channel: defaults GOPATH under the tools home" {
  PROJ="$BATS_TEST_TMPDIR/proj"
  unset GOPATH
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  mkdir -p "$PROJ"
  stub_go

  register_channel() { :; }
  source "$SHELLOPS_DIR/lib/golang/go-install.channel.op.sh"
  @obj at79 '.version' 1.0.0 '.pkg' example.com/sometool
  __golang__install__install sometool "$at79"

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
  system_packages__install() { printf '%s %s\n' "$1" "$2" > "$FAKE_PROJ/installed"; }
  __tools_api__start_over() { printf '%s\n' "$*" > "$FAKE_PROJ/restarted"; }

  # The shell loads one backend, so a run without jq is a backend that
  # answers it has none, not a switch to a backend that is not loaded.
  __structs__backend_has_jq() { println false; }
  run __tools_api__bootstrap_jq --check
  assert_success
  assert_equal "$(cat "$FAKE_PROJ/installed")" "jq 1.7.1"
  assert_equal "$(cat "$FAKE_PROJ/restarted")" "--check"
}

@test "bootstrap: with the jq backend loaded, nothing is installed and the run goes on" {
  reset_state
  system_packages__install() { printf 'ran\n' > "$FAKE_PROJ/installed"; }

  run __tools_api__bootstrap_jq --check
  assert_success
  [ ! -f "$FAKE_PROJ/installed" ]
}

@test "bootstrap: a restart that still has no jq fails instead of restarting again" {
  reset_state
  system_packages__install() { printf 'ran\n' > "$FAKE_PROJ/installed"; }

  export SHELLOPS_INSTALL_BOOTSTRAPPED=1
  __structs__backend_has_jq() { __structs__RESULT=false; }
  run __tools_api__bootstrap_jq --check
  unset SHELLOPS_INSTALL_BOOTSTRAPPED
  assert_failure
  assert_output --partial "jq is still missing"
  [ ! -f "$FAKE_PROJ/installed" ]
}

@test "cargo_binstall: passes GITHUB_TOKEN to cargo binstall when the variable is set, and no token flag without it" {
  function cargo() { echo "cargo $*"; }

  @obj at81 '.version' '0.22.2'
  GITHUB_TOKEN="t0k" run __cargo__binstall__install cargo-audit "$at81"
  assert_success
  assert_output --partial "--github-token t0k"

  unset GITHUB_TOKEN
  @obj at82 '.version' '0.22.2'
  run __cargo__binstall__install cargo-audit "$at82"
  assert_success
  refute_output --partial "--github-token"
}

@test "cargo_binstall: an entry naming its release archive installs from it, for the musl target, into cargo's bin dir, and never runs cargo" {
  function cargo() { echo "cargo $*"; }
  cargo__prebuilt__install() { echo "prebuilt $*"; }
  export CARGO_HOME="$BATS_TEST_TMPDIR/cargo"

  @true at83
  @obj at84 \
    '.version' '0.9.144' \
    '.musl'    "$at83" \
    '.release' 'https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-{ version }/cargo-nextest-{ version }-{ target }.tar.gz'
  run __cargo__binstall__install cargo-nextest "$at84"
  assert_success
  assert_output --partial "prebuilt cargo-nextest https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-0.9.144/cargo-nextest-0.9.144-$(uname -m)-unknown-linux-musl.tar.gz $BATS_TEST_TMPDIR/cargo/bin"
  refute_output --partial "cargo binstall"
}

@test "cargo_binstall: a release entry without musl installs the host's own target, under the bin name it gives" {
  cargo__prebuilt__install() { echo "prebuilt $*"; }
  export CARGO_HOME="$BATS_TEST_TMPDIR/cargo"

  @obj at85 \
    '.version' '0.22.2' \
    '.bin'     'audit' \
    '.release' 'https://github.com/rustsec/rustsec/releases/download/cargo-audit/v{ version }/cargo-audit-{ target }-v{ version }.tgz'
  run __cargo__binstall__install cargo-audit "$at85"
  assert_success
  assert_output --partial "prebuilt audit https://github.com/rustsec/rustsec/releases/download/cargo-audit/v0.22.2/cargo-audit-$(xplat__host_triple)-v0.22.2.tgz"
}

@test "cargo_binstall: uninstalling a release entry removes the binary from cargo's bin dir, and nothing else" {
  function cargo() { echo "cargo $*"; }
  export CARGO_HOME="$BATS_TEST_TMPDIR/cargo"
  mkdir -p "$CARGO_HOME/bin"
  touch "$CARGO_HOME/bin/cargo-nextest" "$CARGO_HOME/bin/cargo-audit"

  @obj at86 '.version' '0.9.144' '.release' 'https://github.com/o/r/{ version }-{ target }.tar.gz'
  run __cargo__binstall__uninstall cargo-nextest "$at86"
  assert_success
  refute_output --partial "cargo uninstall"
  [ ! -e "$CARGO_HOME/bin/cargo-nextest" ]
  [ -e "$CARGO_HOME/bin/cargo-audit" ]
}
