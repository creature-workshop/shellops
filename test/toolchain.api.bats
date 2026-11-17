#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/toolchain/api.sh"

  @obj RESOLVER \
    '.registry' '{}' \
    '.order'    '[]' \
    '.channels' '{}' \
    '.tools'    '[]'
}

@test "toolchain__with_lock: every channel's tools land keyed by tool, with the channel and origin" {
  run toolchain__with_lock "$RESOLVER" \
    '{"system":{"jq":{"version":"1.7.1"}},"script":{"go":{"version":"1.25.5"}}}' \
    /repo

  @get channel "$output" '.registry."jq".channel'
  assert_equal "$channel" system
  @get version "$output" '.registry."jq".version'
  assert_equal "$version" 1.7.1
  @get origin_dir "$output" '.registry."jq".origin_dir'
  assert_equal "$origin_dir" /repo
  @get go_channel "$output" '.registry."go".channel'
  assert_equal "$go_channel" script
}

@test "toolchain__with_lock: a later lock's entry replaces the one already registered" {
  layered="$(toolchain__with_lock "$RESOLVER" '{"local":{"jq":{"version":"1.0.0"}}}' /base)"

  run toolchain__with_lock "$layered" '{"system":{"jq":{"version":"1.7.1"}}}' /proj
  @get channel "$output" '.registry."jq".channel'
  assert_equal "$channel" system
  @get version "$output" '.registry."jq".version'
  assert_equal "$version" 1.7.1
  @get origin_dir "$output" '.registry."jq".origin_dir'
  assert_equal "$origin_dir" /proj
}

@test "toolchain__with_lock: a git tree records the parent it is reached through when one is given, a tool of another channel does not, and a project's own lock records none" {
  run toolchain__with_lock "$RESOLVER" \
    '{"system":{"jq":{"version":"1.7.1"}},"git":{"shell-docs":{"version":"141d"}}}' \
    /p/shell/.ops \
    shellops

  @get registry "$output" '.registry."shell-docs".via' ''
  assert_equal "$registry" shellops
  @get registry "$output" '.registry."shell-docs".origin_dir'
  assert_equal "$registry" /p/shell/.ops
  @get registry "$output" '.registry."jq".via' ''
  assert_equal "$registry" ''

  run toolchain__with_lock "$RESOLVER" '{"git":{"shell-docs":{"version":"141d"}}}' /p
  @get registry "$output" '.registry."shell-docs".via' ''
  assert_equal "$registry" ''
}

@test "toolchain__with_lock: an empty lock leaves the registry as it was" {
  run toolchain__with_lock "$RESOLVER" '{}' /repo
  @get registry "$output" '.registry'
  @len count "$registry"
  assert_equal "$count" 0
}

@test "toolchain__order: every tool comes after the tools it needs" {
  run toolchain__order '{"eza":{"needs":["cargo"]},"cargo":{"needs":["rustup"]},"rustup":{}}'
  @get order "$output" '.order'
  @join joined "$order" ","
  assert_equal "$joined" "rustup,cargo,eza"
}

@test "toolchain__order: a tool needing nothing is its own whole order" {
  run toolchain__order '{"jq":{}}'
  @get order "$output" '.order'
  @join joined "$order" ","
  assert_equal "$joined" jq
}

@test "toolchain__order: a cycle is reported instead of an order, naming a tool in it" {
  run toolchain__order '{"a":{"needs":["b"]},"b":{"needs":["a"]}}'
  @get error "$output" '.error'
  assert_equal "$error" "Circular dependency detected involving 'a'"
}

@test "toolchain__order: a need nothing registered is reported, naming both tools" {
  run toolchain__order '{"a":{"needs":["z"]}}'
  @get error "$output" '.error'
  assert_equal "$error" "Tool 'a' needs 'z', which is not registered"
}

@test "toolchain__with_scripts: each tool's installer and uninstaller land on its entry" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  @arr empty
  run toolchain__with_scripts "$registered" \
    "$empty" \
    "/repo/plugins/tools/zig.installer.sh" \
    "/repo/plugins/tools/zig.uninstaller.sh" \
    /repo/plugins/tools

  @get installer_path "$output" '.resolver.registry."zig".installer_path'
  assert_equal "$installer_path" /repo/plugins/tools/zig.installer.sh
  @get uninstaller_path "$output" '.resolver.registry."zig".uninstaller_path'
  assert_equal "$uninstaller_path" /repo/plugins/tools/zig.uninstaller.sh
  @get errors "$output" '.errors'
  @len count "$errors"
  assert_equal "$count" 0
}

@test "toolchain__with_scripts: the last path for a tool is the one recorded" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  @arr empty
  run toolchain__with_scripts "$registered" \
    "$empty" \
    "$(printf '/repo/plugins/tools/zig.installer.sh\n/proj/scripts/zig.installer.sh')" \
    "$(printf '/repo/plugins/tools/zig.uninstaller.sh\n/proj/scripts/zig.uninstaller.sh')" \
    /proj/scripts

  @get installer_path "$output" '.resolver.registry."zig".installer_path'
  assert_equal "$installer_path" /proj/scripts/zig.installer.sh
}

@test "toolchain__with_scripts: a script channel tool with no scripts is complained about" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  @arr empty
  run toolchain__with_scripts "$registered" "$empty" "" "" /proj/scripts
  @get errors "$output" '.errors[0]'
  assert_equal "$errors" "script tool 'zig' is missing a .installer.sh in /proj/scripts"
  @get second_errors "$output" '.errors[1]'
  assert_equal "$second_errors" "script tool 'zig' is missing a .uninstaller.sh in /proj/scripts"
}

@test "toolchain__with_scripts: a script with no counterpart is complained about" {
  @arr empty
  run toolchain__with_scripts "$RESOLVER" "$empty" "/proj/scripts/orphan.installer.sh" "" /proj/scripts
  @get errors "$output" '.errors[0]'
  assert_equal "$errors" "Found orphan.installer.sh but no matching orphan.uninstaller.sh"
}

@test "toolchain__with_scripts: a tool of another channel is left without script paths" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"system":{"jq":{"version":"1.7.1"}}}' /repo)"

  @arr empty
  run toolchain__with_scripts "$registered" "$empty" "" "" /proj/scripts
  @get errors "$output" '.errors'
  @len count "$errors"
  assert_equal "$count" 0
  @get installer_path "$output" '.resolver.registry."jq".installer_path'
  assert_equal "$installer_path" null
}

@test "toolchain__with_scripts: a tool a plugin provisions needs no scripts" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"cursor-agent":{"version":"1.0.0"}}}' /repo)"

  @arr names cursor-agent
  run toolchain__with_scripts "$registered" "$names" "" "" /proj/scripts
  @get errors "$output" '.errors'
  @len count "$errors"
  assert_equal "$count" 0
  @get installer_path "$output" '.resolver.registry."cursor-agent".installer_path'
  assert_equal "$installer_path" null
}

@test "toolchain__with_need: the need is recorded on the tool" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"cargo-binstall":{"eza":{"version":"0.23.4"}}}' /repo)"

  run toolchain__with_need "$registered" eza cargo-binstall
  @get needs "$output" '.registry."eza".needs'
  @join joined "$needs" ","
  assert_equal "$joined" cargo-binstall
}

@test "toolchain__with_need: a need already recorded is not recorded twice" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"cargo-binstall":{"eza":{"version":"0.23.4"}}}' /repo)"
  once="$(toolchain__with_need "$registered" eza cargo-binstall)"

  run toolchain__with_need "$once" eza cargo-binstall
  @get needs "$output" '.registry."eza".needs'
  @join joined "$needs" ","
  assert_equal "$joined" cargo-binstall
}

@test "toolchain__row: the tool's entry comes back field by field" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"npm":{"puppeteer-core":{"version":"25.9.0"}}}' /repo)"

  run toolchain__row "$registered" puppeteer-core
  @get tool "$output" '.tool'
  assert_equal "$tool" puppeteer-core
  @get channel "$output" '.channel'
  assert_equal "$channel" npm
  @get version "$output" '.version'
  assert_equal "$version" 25.9.0
  @get origin_dir "$output" '.origin_dir'
  assert_equal "$origin_dir" /repo
  @get entry_version "$output" '.entry.version'
  assert_equal "$entry_version" 25.9.0
}

@test "toolchain__row: a tool nothing registered leaves every field of its row null" {
  run toolchain__row "$RESOLVER" no-such-tool
  @get tool "$output" '.tool'
  assert_equal "$tool" no-such-tool
  @get channel "$output" '.channel'
  assert_equal "$channel" null
  @get version "$output" '.version'
  assert_equal "$version" null
}

@test "toolchain__channel_needs: only the tools whose channel names a dependency come back" {
  registered="$(toolchain__with_lock "$RESOLVER" \
    '{"cargo-binstall":{"eza":{"version":"0.23.4"}},"system":{"jq":{"version":"1.7.1"}}}' \
    /repo
  )"
  @obj first '.dependency' cargo-binstall
  @set registered "$registered" '.channels."cargo-binstall"' "$first"

  run toolchain__channel_needs "$registered"
  @len count "$output"
  assert_equal "$count" 1
  @get tool "$output" '.[0].tool'
  assert_equal "$tool" eza
  @get dependency "$output" '.[0].dependency'
  assert_equal "$dependency" cargo-binstall
}
