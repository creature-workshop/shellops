#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash
  REAL_SHELLOPS_DIR="$SHELLOPS_DIR"
  source "$SHELLOPS_DIR/cli/install"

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

  @get channel "$resolver" '.registry."shared-tool".channel'
  assert_equal "$channel" "cargo-install"
  @get proj_channel "$resolver" '.registry."proj-tool".channel'
  assert_equal "$proj_channel" "go-install"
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

  @get version "$resolver" '.registry."mytool".version'
  assert_equal "$version" "2.5.0"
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

  @get channel "$resolver" '.registry."mytool".channel'
  assert_equal "$channel" "cargo-install"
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
  count="$(count_at "$resolver" .registry)"
  assert_equal "$count" "1"
  @get version "$resolver" '.registry."self-tool".version'
  assert_equal "$version" "1.0.0"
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

  @get version "$resolver" '.registry."proj-tool".version'
  assert_equal "$version" "1.0.0"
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

  @get channel "$resolver" '.registry."linter".channel'
  assert_equal "$channel" "local"
  @get formatter_channel "$resolver" '.registry."formatter".channel'
  assert_equal "$formatter_channel" "cargo-install"
  @get absorber_channel "$resolver" '.registry."absorber".channel'
  assert_equal "$absorber_channel" "cargo-install"

  local count
  count="$(count_at "$resolver" .registry)"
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
  assert_equal "$(json_at "$resolver" .tools)" '["vercel"]'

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

  @get channel "$resolver" '.registry."rustup".channel'
  assert_equal "$channel" "script"
  @get version "$resolver" '.registry."rustup".version'
  assert_equal "$version" "1.28.2"
  assert_equal "$(json_at "$resolver" '.registry."rustup".needs')" '["build-essential"]'
  assert_equal "$(json_at "$resolver" '.registry."mytool".needs')" '["rustup"]'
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
  @get registry "$resolver" '.registry'
  order=$(__tools_api__resolve_order "$registry")
  @set resolver "$resolver" '.order' "$order"

  @get channel "$resolver" '.registry."cargo-binstall".channel'
  assert_equal "$channel" "cargo-install"
  @get version "$resolver" '.registry."cargo-binstall".version'
  assert_equal "$version" "1.18.0"
  assert_equal "$(json_at "$resolver" '.registry."cargo-binstall".needs')" '["rustup"]'
  assert_equal "$(json_at "$resolver" '.registry."eza".needs')" '["cargo-binstall"]'
  @get first_order "$resolver" '.order[0]'
  assert_equal "$first_order" "build-essential"
  @get second_order "$resolver" '.order[1]'
  assert_equal "$second_order" "rustup"
  @get third_order "$resolver" '.order[2]'
  assert_equal "$third_order" "cargo-binstall"
  @get fourth_order "$resolver" '.order[3]'
  assert_equal "$fourth_order" "eza"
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

  @get channel "$resolver" '.registry."go".channel'
  assert_equal "$channel" "script"
  @get version "$resolver" '.registry."go".version'
  assert_equal "$version" "1.25.5"
  assert_equal "$(json_at "$resolver" '.registry."lefthook".needs')" '["go"]'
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

  @get version "$resolver" '.registry."cargo-binstall".version'
  assert_equal "$version" "9.9.9"
  assert_equal "$(json_at "$resolver" '.registry."cargo-binstall".needs')" '["rustup"]'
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

  @get installer_path "$resolver" '.registry."mytool".installer_path'
  assert_equal \
    "$installer_path" \
    "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  @get uninstaller_path "$resolver" '.registry."mytool".uninstaller_path'
  assert_equal \
    "$uninstaller_path" \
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
  @get installer_path "$resolver" '.registry."demo".installer_path'
  assert_equal "$installer_path" null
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

  @obj installer_path '.installer_path' "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  run __toolchain__script_channel__install mytool "$installer_path"
  assert_success
  assert_output "ran mytool.installer.sh"
}

@test "script channel: an installer that fails fails the install" {
  reset_state
  write_tool_script mytool.installer.sh 3

  @obj installer_path '.installer_path' "$FAKE_PROJ/plugins/tools/mytool.installer.sh"
  run __toolchain__script_channel__install mytool "$installer_path"
  assert_failure 3
  assert_output "ran mytool.installer.sh"
}

@test "script channel: an uninstaller that succeeds uninstalls quietly" {
  reset_state
  write_tool_script mytool.uninstaller.sh 0

  @obj uninstaller_path '.uninstaller_path' "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh"
  run __toolchain__script_channel__uninstall mytool "$uninstaller_path"
  assert_success
  assert_output "ran mytool.uninstaller.sh"
}

@test "script channel: an uninstaller that fails fails the uninstall" {
  reset_state
  write_tool_script mytool.uninstaller.sh 1

  @obj uninstaller_path '.uninstaller_path' "$FAKE_PROJ/plugins/tools/mytool.uninstaller.sh"
  run __toolchain__script_channel__uninstall mytool "$uninstaller_path"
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
  @obj empty
  run __toolchain__script_channel__installed sh "$empty"
  assert_output true
  @obj empty
  run __toolchain__script_channel__installed no-such-tool-anywhere "$empty"
  assert_output false
}

@test "script channel: a project's installer script provisions the tool even when a plugin is registered for it" {
  reset_state
  load_demo_plugin
  write_tool_script demo.installer.sh 0
  write_tool_script demo.uninstaller.sh 0
  @obj requirements \
    '.version' 1.2.3 \
    '.installer_path' "$FAKE_PROJ/plugins/tools/demo.installer.sh" \
    '.uninstaller_path' "$FAKE_PROJ/plugins/tools/demo.uninstaller.sh"

  run __toolchain__script_channel__install demo "$requirements"
  assert_success
  assert_output "ran demo.installer.sh"

  run __toolchain__script_channel__uninstall demo "$requirements"
  assert_success
  assert_output "ran demo.uninstaller.sh"
}

@test "script channel probe: a tool the project's installer script provisions is judged by PATH, not by its plugin" {
  reset_state
  load_demo_plugin
  touch "$FAKE_PROJ/marker"
  @obj requirements \
    '.version' 1.2.3 \
    '.marker' "$FAKE_PROJ/marker" \
    '.installer_path' "$FAKE_PROJ/plugins/tools/demo.installer.sh"

  run __toolchain__script_channel__installed demo "$requirements"
  assert_output false
}

@test "script channel: activating a tool its plugin judges runs the plugin's install, a tool judged by PATH nothing" {
  reset_state
  load_demo_plugin
  @obj requirements '.version' 1.2.3 '.marker' "$FAKE_PROJ/marker"

  run __toolchain__script_channel__activate libless "$requirements"
  assert_success
  assert_output ""

  run __toolchain__script_channel__activate demo "$requirements"
  assert_success
  assert_output "installed demo 1.2.3"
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
  @get dependency "$resolver" '.channels.demo.dependency'
  assert_equal "$dependency" demo-dep
  @get cargo_dependency "$resolver" '.channels."cargo-install".dependency'
  assert_equal "$cargo_dependency" rustup
  @get version "$resolver" '.channels."cargo-install".dependency_default.version'
  assert_equal "$version" 1.28.2
}

@test "tool_installed: asks the channel's probe, handing it the tool and its entry, by name or alias" {
  reset_state
  load_demo_channel
  @obj channel '.channel' demo '.version' 1.0.0 '.marker' "$FAKE_PROJ/lib-tool"
  @set resolver "$resolver" '.registry."lib-tool"' "$channel"
  @obj channel '.channel' demo-alias '.version' 1.0.0 '.marker' "$FAKE_PROJ/other-tool"
  @set resolver "$resolver" '.registry."other-tool"' "$channel"

  assert_equal "$(__tools_api__tool_installed lib-tool)" false
  touch "$FAKE_PROJ/lib-tool"
  assert_equal "$(__tools_api__tool_installed lib-tool)" true
  assert_equal "$(__tools_api__tool_installed other-tool)" false
}

@test "skip_installed: an installed tool is handed to its channel's activate, then skipped" {
  reset_state
  load_demo_channel
  touch "$FAKE_PROJ/lib-tool"
  @obj channel '.channel' demo-alias '.version' 1.0.0 '.marker' "$FAKE_PROJ/lib-tool"
  @set resolver "$resolver" '.registry."lib-tool"' "$channel"

  run __tools_api__skip_installed lib-tool
  assert_success
  assert_line "activated lib-tool 1.0.0"
  assert_line true
}

@test "dispatch_tool: a tool whose channel no plugin carries is refused by that name" {
  reset_state
  @obj channel '.channel' nowhere '.version' 1.0.0
  @set resolver "$resolver" '.registry."odd"' "$channel"

  @wrap odd odd
  run __tools_api__dispatch_tool "$odd" toolchain__channel__install_tool install __tools_api__skip_installed
  assert_failure
  assert_output --partial "No channel registered as 'nowhere' for odd"
}

@test "dispatch_tool: an install through a channel whose own tool is missing is refused with the install to run" {
  reset_state
  load_demo_channel
  @obj channel '.channel' demo '.version' 1.0.0 '.marker' "$FAKE_PROJ/mytool"
  @set resolver "$resolver" '.registry."mytool"' "$channel"

  @wrap mytool mytool
  run __tools_api__dispatch_tool "$mytool" toolchain__channel__install_tool install __tools_api__skip_installed
  assert_failure
  assert_output --partial "channel demo needs demo-dep; install with ops install demo-dep"
  [ ! -f "$FAKE_PROJ/mytool" ]
}

@test "tool_installed: a channel without a probe looks for the tool on PATH" {
  reset_state
  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$channel"
  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."no-such-tool-here"' "$channel"

  assert_equal "$(__tools_api__tool_installed sh)" true
  assert_equal "$(__tools_api__tool_installed no-such-tool-here)" false
}

@test "skip_installed: an installed tool is skipped, a missing one is not" {
  reset_state
  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$channel"
  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."no-such-tool-here"' "$channel"

  assert_equal "$(__tools_api__skip_installed sh)" true
  assert_equal "$(__tools_api__skip_installed no-such-tool-here)" false
}

@test "skip_installed: --force and a variant override never skip" {
  reset_state
  @obj channel '.channel' cargo-install '.version' 1.0.0 '.override' nightly
  @set resolver "$resolver" '.registry."sh"' "$channel"
  assert_equal "$(__tools_api__skip_installed sh)" false

  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$channel"
  __tools_api__FLAG_FORCE=true
  assert_equal "$(__tools_api__skip_installed sh)" false
}

@test "skip_not_installed: a missing tool is skipped, an installed one is not" {
  reset_state
  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."sh"' "$channel"
  @obj channel '.channel' cargo-install '.version' 1.0.0
  @set resolver "$resolver" '.registry."no-such-tool-here"' "$channel"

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

  @get version "$resolver" '.registry."node".version'
  assert_equal "$version" "24.20.0"
  @get needs "$resolver" '.registry."puppeteer-core".needs'
  @join joined "$needs" ","
  assert_equal "$joined" "node"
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

  @get registry "$resolver" '.registry'
  run __tools_api__resolve_order "$registry"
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

  @obj version '.version' 25.9.0
  run __node__npm_channel__install puppeteer-core "$version"
  assert_success
  assert_output --partial "ran npm install --prefix $NODE_PACKAGES_HOME/puppeteer-core"
  assert_output --partial "puppeteer-core@25.9.0"
}

@test "npm channel: honours a package name override" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  @obj version '.version' 5.9.2 '.pkg' typescript
  run __node__npm_channel__install tsc "$version"
  assert_success
  assert_output --partial "--prefix $NODE_PACKAGES_HOME/tsc"
  assert_output --partial "typescript@5.9.2"
}

@test "npm channel: a bin is shimmed onto PATH under the tool's name" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  stub_npm

  @obj paths '.version' 59.10.0 '.bin' dist/vc.js
  __node__npm_channel__install vercel "$paths"

  [ -x "$NODE_PACKAGES_HOME/vercel/bin/vercel" ]
  grep -qF "node_modules/vercel/dist/vc.js" "$NODE_PACKAGES_HOME/vercel/bin/vercel"
  run ! grep -qF "$NODE_PACKAGES_HOME" "$NODE_PACKAGES_HOME/vercel/bin/vercel"
  grep -qF "$NODE_PACKAGES_HOME/vercel/bin" "$PROJ/.ops/cache/env.sh"
}

@test "npm channel: a library gets no shim" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  stub_npm

  @obj version '.version' 25.9.0
  __node__npm_channel__install puppeteer-core "$version"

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

  @obj version '.version' 5.9.2 '.pkg' typescript
  assert_equal "$(__node__npm_channel__installed tsc "$version")" true
}

@test "npm channel: uninstall removes the tool's home" {
  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  npm_fixture puppeteer-core puppeteer-core 25.9.0

  @obj version '.version' 25.9.0
  run __node__npm_channel__uninstall puppeteer-core "$version"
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

  @arr names puppeteer-core
  run tools_check "$names"
  assert_success
  assert_line --partial "✗"

  npm_fixture puppeteer-core puppeteer-core 25.9.0
  @arr names puppeteer-core
  run tools_check "$names"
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

  @wrap wrapped puppeteer-core
  run __tools_api__install_tool "$wrapped"
  assert_success
  assert_output --partial "already installed, skipping"
  refute_output --partial "ran npm"
}

@test "cargo_binstall: installs the pinned version of the crate" {
  function cargo() { echo "cargo $*"; }

  @obj version '.version' '0.35.4'
  run __cargo__binstall__install cargo-tarpaulin "$version"
  assert_success
  assert_output --partial "cargo-tarpaulin@0.35.4"
}

@test "cargo_binstall: targets musl when the entry asks for it" {
  function cargo() { echo "cargo $*"; }

  @true musl
  @obj version \
    '.version' '0.35.4' \
    '.musl'    "$musl"
  run __cargo__binstall__install cargo-tarpaulin "$version"
  assert_success
  assert_output --partial "--target $(uname -m)-unknown-linux-musl"
}

@test "cargo_binstall: leaves the target alone by default" {
  function cargo() { echo "cargo $*"; }

  @obj version '.version' '0.22.2'
  run __cargo__binstall__install cargo-audit "$version"
  assert_success
  refute_output --partial "--target"
}

@test "cargo_binstall: leaves the target alone when musl is false" {
  function cargo() { echo "cargo $*"; }

  @false musl
  @obj version \
    '.version' '0.22.2' \
    '.musl'    "$musl"
  run __cargo__binstall__install cargo-audit "$version"
  assert_success
  refute_output --partial "--target"
}

@test "cargo_binstall: keeps explicit args alongside the musl target" {
  function cargo() { echo "cargo $*"; }

  @true musl
  @obj version \
    '.version' '0.13.2' \
    '.args'    '--disable-strategies compile' \
    '.musl'    "$musl"
  run __cargo__binstall__install cargo-fuzz "$version"
  assert_success
  assert_output --partial "--disable-strategies compile"
  assert_output --partial "--target $(uname -m)-unknown-linux-musl"
}

@test "cargo_binstall: honours a crate name override" {
  function cargo() { echo "cargo $*"; }

  @obj version \
    '.version' '1.2.3' \
    '.crate'   'some-crate'
  run __cargo__binstall__install some-binary "$version"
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
  @obj paths '.version' 1.0.0 '.pkg' example.com/sometool
  __golang__install__install sometool "$paths"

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
  @obj paths '.version' 1.0.0 '.pkg' example.com/sometool
  __golang__install__install sometool "$paths"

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

@test "cargo_binstall: passes GITHUB_TOKEN to cargo binstall when the variable is set, and no token flag without it" {
  function cargo() { echo "cargo $*"; }

  @obj version '.version' '0.22.2'
  GITHUB_TOKEN="t0k" run __cargo__binstall__install cargo-audit "$version"
  assert_success
  assert_output --partial "--github-token t0k"

  unset GITHUB_TOKEN
  @obj version '.version' '0.22.2'
  run __cargo__binstall__install cargo-audit "$version"
  assert_success
  refute_output --partial "--github-token"
}

@test "cargo_binstall: an entry naming its release archive installs from it, for the musl target, into cargo's bin dir, and never runs cargo" {
  function cargo() { echo "cargo $*"; }
  cargo__prebuilt__install() { echo "prebuilt $*"; }
  export CARGO_HOME="$BATS_TEST_TMPDIR/cargo"

  @true musl
  @obj version \
    '.version' '0.9.144' \
    '.musl'    "$musl" \
    '.release' 'https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-{ version }/cargo-nextest-{ version }-{ target }.tar.gz'
  run __cargo__binstall__install cargo-nextest "$version"
  assert_success
  assert_output --partial "prebuilt cargo-nextest https://github.com/nextest-rs/nextest/releases/download/cargo-nextest-0.9.144/cargo-nextest-0.9.144-$(uname -m)-unknown-linux-musl.tar.gz $BATS_TEST_TMPDIR/cargo/bin"
  refute_output --partial "cargo binstall"
}

@test "cargo_binstall: a release entry without musl installs the host's own target, under the bin name it gives" {
  cargo__prebuilt__install() { echo "prebuilt $*"; }
  export CARGO_HOME="$BATS_TEST_TMPDIR/cargo"

  @obj paths \
    '.version' '0.22.2' \
    '.bin'     'audit' \
    '.release' 'https://github.com/rustsec/rustsec/releases/download/cargo-audit/v{ version }/cargo-audit-{ target }-v{ version }.tgz'
  run __cargo__binstall__install cargo-audit "$paths"
  assert_success
  assert_output --partial "prebuilt audit https://github.com/rustsec/rustsec/releases/download/cargo-audit/v0.22.2/cargo-audit-$(xplat__host_triple)-v0.22.2.tgz"
}

@test "cargo_binstall: uninstalling a release entry removes the binary from cargo's bin dir, and nothing else" {
  function cargo() { echo "cargo $*"; }
  export CARGO_HOME="$BATS_TEST_TMPDIR/cargo"
  mkdir -p "$CARGO_HOME/bin"
  touch "$CARGO_HOME/bin/cargo-nextest" "$CARGO_HOME/bin/cargo-audit"

  @obj paths '.version' '0.9.144' '.release' 'https://github.com/o/r/{ version }-{ target }.tar.gz'
  run __cargo__binstall__uninstall cargo-nextest "$paths"
  assert_success
  refute_output --partial "cargo uninstall"
  [ ! -e "$CARGO_HOME/bin/cargo-nextest" ]
  [ -e "$CARGO_HOME/bin/cargo-audit" ]
}
