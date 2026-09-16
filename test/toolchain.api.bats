#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/toolchain/api.sh"

  RESOLVER="$(@obj \
    '.registry' '{}' \
    '.order'    '[]' \
    '.channels' '{}' \
    '.tools'    '[]'
  )"
}

@test "toolchain_with_lock: every channel's tools land keyed by tool, with the channel and origin" {
  run toolchain_with_lock "$RESOLVER" \
    '{"system":{"jq":{"version":"1.7.1"}},"script":{"go":{"version":"1.25.5"}}}' \
    /repo

  assert_equal "$(@get "$output" '.registry."jq".channel')" system
  assert_equal "$(@get "$output" '.registry."jq".version')" 1.7.1
  assert_equal "$(@get "$output" '.registry."jq".origin_dir')" /repo
  assert_equal "$(@get "$output" '.registry."go".channel')" script
}

@test "toolchain_with_lock: a later lock's entry replaces the one already registered" {
  layered="$(toolchain_with_lock "$RESOLVER" '{"local":{"jq":{"version":"1.0.0"}}}' /base)"

  run toolchain_with_lock "$layered" '{"system":{"jq":{"version":"1.7.1"}}}' /proj
  assert_equal "$(@get "$output" '.registry."jq".channel')" system
  assert_equal "$(@get "$output" '.registry."jq".version')" 1.7.1
  assert_equal "$(@get "$output" '.registry."jq".origin_dir')" /proj
}

@test "toolchain_with_lock: an empty lock leaves the registry as it was" {
  run toolchain_with_lock "$RESOLVER" '{}' /repo
  assert_equal "$(@len "$(@get "$output" '.registry')")" 0
}

@test "toolchain_order: every tool comes after the tools it needs" {
  run toolchain_order '{"eza":{"needs":["cargo"]},"cargo":{"needs":["rustup"]},"rustup":{}}'
  assert_equal "$(@join "$(@get "$output" '.order')" ",")" "rustup,cargo,eza"
}

@test "toolchain_order: a tool needing nothing is its own whole order" {
  run toolchain_order '{"jq":{}}'
  assert_equal "$(@join "$(@get "$output" '.order')" ",")" jq
}

@test "toolchain_order: a cycle is reported instead of an order, naming a tool in it" {
  run toolchain_order '{"a":{"needs":["b"]},"b":{"needs":["a"]}}'
  assert_equal "$(@get "$output" '.error')" "Circular dependency detected involving 'a'"
}

@test "toolchain_order: a need nothing registered is reported, naming both tools" {
  run toolchain_order '{"a":{"needs":["z"]}}'
  assert_equal "$(@get "$output" '.error')" "Tool 'a' needs 'z', which is not registered"
}

@test "toolchain_with_scripts: each tool's installer and uninstaller land on its entry" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  run toolchain_with_scripts "$registered" \
    "" \
    "/repo/plugins/tools/zig.installer.sh" \
    "/repo/plugins/tools/zig.uninstaller.sh" \
    /repo/plugins/tools

  assert_equal "$(@get "$output" '.resolver.registry."zig".installer_path')" /repo/plugins/tools/zig.installer.sh
  assert_equal "$(@get "$output" '.resolver.registry."zig".uninstaller_path')" /repo/plugins/tools/zig.uninstaller.sh
  assert_equal "$(@len "$(@get "$output" '.errors')")" 0
}

@test "toolchain_with_scripts: the last path for a tool is the one recorded" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  run toolchain_with_scripts "$registered" \
    "" \
    "$(printf '/repo/plugins/tools/zig.installer.sh\n/proj/scripts/zig.installer.sh')" \
    "$(printf '/repo/plugins/tools/zig.uninstaller.sh\n/proj/scripts/zig.uninstaller.sh')" \
    /proj/scripts

  assert_equal "$(@get "$output" '.resolver.registry."zig".installer_path')" /proj/scripts/zig.installer.sh
}

@test "toolchain_with_scripts: a script channel tool with no scripts is complained about" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  run toolchain_with_scripts "$registered" "" "" "" /proj/scripts
  assert_equal "$(@get "$output" '.errors[0]')" "script tool 'zig' is missing a .installer.sh in /proj/scripts"
  assert_equal "$(@get "$output" '.errors[1]')" "script tool 'zig' is missing a .uninstaller.sh in /proj/scripts"
}

@test "toolchain_with_scripts: a script with no counterpart is complained about" {
  run toolchain_with_scripts "$RESOLVER" "" "/proj/scripts/orphan.installer.sh" "" /proj/scripts
  assert_equal "$(@get "$output" '.errors[0]')" "Found orphan.installer.sh but no matching orphan.uninstaller.sh"
}

@test "toolchain_with_scripts: a tool of another channel is left without script paths" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"system":{"jq":{"version":"1.7.1"}}}' /repo)"

  run toolchain_with_scripts "$registered" "" "" "" /proj/scripts
  assert_equal "$(@len "$(@get "$output" '.errors')")" 0
  assert_equal "$(@get "$output" '.resolver.registry."jq".installer_path')" null
}

@test "toolchain_with_scripts: a tool's plugin lands on its entry, and it needs no scripts" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"script":{"cursor-agent":{"version":"1.0.0"}}}' /repo)"

  run toolchain_with_scripts "$registered" "/repo/plugins/tools/cursor-agent.tool.op.sh" "" "" /proj/scripts
  assert_equal "$(@get "$output" '.resolver.registry."cursor-agent".plugin_path')" /repo/plugins/tools/cursor-agent.tool.op.sh
  assert_equal "$(@get "$output" '.resolver.registry."cursor-agent".installer_path')" null
  assert_equal "$(@len "$(@get "$output" '.errors')")" 0
}

@test "toolchain_with_scripts: the last plugin path for a tool is the one recorded" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"script":{"demo":{"version":"1.0.0"}}}' /repo)"

  run toolchain_with_scripts "$registered" \
    "$(printf '/repo/plugins/tools/demo.tool.op.sh\n/proj/scripts/demo.tool.op.sh')" \
    "" \
    "" \
    /proj/scripts

  assert_equal "$(@get "$output" '.resolver.registry."demo".plugin_path')" /proj/scripts/demo.tool.op.sh
}

@test "toolchain_with_need: the need is recorded on the tool" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"cargo-binstall":{"eza":{"version":"0.23.4"}}}' /repo)"

  run toolchain_with_need "$registered" eza cargo-binstall
  assert_equal "$(@join "$(@get "$output" '.registry."eza".needs')" ",")" cargo-binstall
}

@test "toolchain_with_need: a need already recorded is not recorded twice" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"cargo-binstall":{"eza":{"version":"0.23.4"}}}' /repo)"
  once="$(toolchain_with_need "$registered" eza cargo-binstall)"

  run toolchain_with_need "$once" eza cargo-binstall
  assert_equal "$(@join "$(@get "$output" '.registry."eza".needs')" ",")" cargo-binstall
}

@test "toolchain_row: the tool's entry and its channel's functions come back together" {
  registered="$(toolchain_with_lock "$RESOLVER" '{"npm":{"puppeteer-core":{"version":"25.9.0"}}}' /repo)"
  registered="$(@set "$registered" '.channels."npm"' "$(@obj \
    '.install_fn'   npm_install \
    '.uninstall_fn' npm_uninstall \
    '.probe_fn'     npm_installed
  )")"

  run toolchain_row "$registered" puppeteer-core
  assert_equal "$(@get "$output" '.tool')" puppeteer-core
  assert_equal "$(@get "$output" '.channel')" npm
  assert_equal "$(@get "$output" '.version')" 25.9.0
  assert_equal "$(@get "$output" '.probe_fn')" npm_installed
  assert_equal "$(@get "$output" '.install_fn')" npm_install
  assert_equal "$(@get "$output" '.entry.version')" 25.9.0
}

@test "toolchain_row: a tool nothing registered leaves every field of its row null" {
  run toolchain_row "$RESOLVER" no-such-tool
  assert_equal "$(@get "$output" '.tool')" no-such-tool
  assert_equal "$(@get "$output" '.channel')" null
  assert_equal "$(@get "$output" '.probe_fn')" null
}

@test "toolchain_channel_needs: only the tools whose channel names a dependency come back" {
  registered="$(toolchain_with_lock "$RESOLVER" \
    '{"cargo-binstall":{"eza":{"version":"0.23.4"}},"system":{"jq":{"version":"1.7.1"}}}' \
    /repo
  )"
  registered="$(@set "$registered" '.channels."cargo-binstall"' "$(@obj '.dependency' cargo-binstall)")"

  run toolchain_channel_needs "$registered"
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0].tool')" eza
  assert_equal "$(@get "$output" '.[0].dependency')" cargo-binstall
}
