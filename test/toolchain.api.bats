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

  @get at1 "$output" '.registry."jq".channel'
  assert_equal "$at1" system
  @get at2 "$output" '.registry."jq".version'
  assert_equal "$at2" 1.7.1
  @get at3 "$output" '.registry."jq".origin_dir'
  assert_equal "$at3" /repo
  @get at4 "$output" '.registry."go".channel'
  assert_equal "$at4" script
}

@test "toolchain__with_lock: a later lock's entry replaces the one already registered" {
  layered="$(toolchain__with_lock "$RESOLVER" '{"local":{"jq":{"version":"1.0.0"}}}' /base)"

  run toolchain__with_lock "$layered" '{"system":{"jq":{"version":"1.7.1"}}}' /proj
  @get at5 "$output" '.registry."jq".channel'
  assert_equal "$at5" system
  @get at6 "$output" '.registry."jq".version'
  assert_equal "$at6" 1.7.1
  @get at7 "$output" '.registry."jq".origin_dir'
  assert_equal "$at7" /proj
}

@test "toolchain__with_lock: a git tree records the parent it is reached through when one is given, a tool of another channel does not, and a project's own lock records none" {
  run toolchain__with_lock "$RESOLVER" \
    '{"system":{"jq":{"version":"1.7.1"}},"git":{"shell-docs":{"version":"141d"}}}' \
    /p/shell/.ops \
    shellops

  @get at10 "$output" '.registry."shell-docs".via' ''
  assert_equal "$at10" shellops
  @get at11 "$output" '.registry."shell-docs".origin_dir'
  assert_equal "$at11" /p/shell/.ops
  @get at12 "$output" '.registry."jq".via' ''
  assert_equal "$at12" ''

  run toolchain__with_lock "$RESOLVER" '{"git":{"shell-docs":{"version":"141d"}}}' /p
  @get at13 "$output" '.registry."shell-docs".via' ''
  assert_equal "$at13" ''
}

@test "toolchain__with_lock: an empty lock leaves the registry as it was" {
  run toolchain__with_lock "$RESOLVER" '{}' /repo
  @get at8 "$output" '.registry'
  @len at9 "$at8"
  assert_equal "$at9" 0
}

@test "toolchain__order: every tool comes after the tools it needs" {
  run toolchain__order '{"eza":{"needs":["cargo"]},"cargo":{"needs":["rustup"]},"rustup":{}}'
  @get at10 "$output" '.order'
  @join at11 "$at10" ","
  assert_equal "$at11" "rustup,cargo,eza"
}

@test "toolchain__order: a tool needing nothing is its own whole order" {
  run toolchain__order '{"jq":{}}'
  @get at12 "$output" '.order'
  @join at13 "$at12" ","
  assert_equal "$at13" jq
}

@test "toolchain__order: a cycle is reported instead of an order, naming a tool in it" {
  run toolchain__order '{"a":{"needs":["b"]},"b":{"needs":["a"]}}'
  @get at14 "$output" '.error'
  assert_equal "$at14" "Circular dependency detected involving 'a'"
}

@test "toolchain__order: a need nothing registered is reported, naming both tools" {
  run toolchain__order '{"a":{"needs":["z"]}}'
  @get at15 "$output" '.error'
  assert_equal "$at15" "Tool 'a' needs 'z', which is not registered"
}

@test "toolchain__with_scripts: each tool's installer and uninstaller land on its entry" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  @arr at16
  run toolchain__with_scripts "$registered" \
    "$at16" \
    "/repo/plugins/tools/zig.installer.sh" \
    "/repo/plugins/tools/zig.uninstaller.sh" \
    /repo/plugins/tools

  @get at17 "$output" '.resolver.registry."zig".installer_path'
  assert_equal "$at17" /repo/plugins/tools/zig.installer.sh
  @get at18 "$output" '.resolver.registry."zig".uninstaller_path'
  assert_equal "$at18" /repo/plugins/tools/zig.uninstaller.sh
  @get at19 "$output" '.errors'
  @len at20 "$at19"
  assert_equal "$at20" 0
}

@test "toolchain__with_scripts: the last path for a tool is the one recorded" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  @arr at21
  run toolchain__with_scripts "$registered" \
    "$at21" \
    "$(printf '/repo/plugins/tools/zig.installer.sh\n/proj/scripts/zig.installer.sh')" \
    "$(printf '/repo/plugins/tools/zig.uninstaller.sh\n/proj/scripts/zig.uninstaller.sh')" \
    /proj/scripts

  @get at22 "$output" '.resolver.registry."zig".installer_path'
  assert_equal "$at22" /proj/scripts/zig.installer.sh
}

@test "toolchain__with_scripts: a script channel tool with no scripts is complained about" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"zig":{"version":"0.16.0"}}}' /repo)"

  @arr at23
  run toolchain__with_scripts "$registered" "$at23" "" "" /proj/scripts
  @get at24 "$output" '.errors[0]'
  assert_equal "$at24" "script tool 'zig' is missing a .installer.sh in /proj/scripts"
  @get at25 "$output" '.errors[1]'
  assert_equal "$at25" "script tool 'zig' is missing a .uninstaller.sh in /proj/scripts"
}

@test "toolchain__with_scripts: a script with no counterpart is complained about" {
  @arr at26
  run toolchain__with_scripts "$RESOLVER" "$at26" "/proj/scripts/orphan.installer.sh" "" /proj/scripts
  @get at27 "$output" '.errors[0]'
  assert_equal "$at27" "Found orphan.installer.sh but no matching orphan.uninstaller.sh"
}

@test "toolchain__with_scripts: a tool of another channel is left without script paths" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"system":{"jq":{"version":"1.7.1"}}}' /repo)"

  @arr at28
  run toolchain__with_scripts "$registered" "$at28" "" "" /proj/scripts
  @get at29 "$output" '.errors'
  @len at30 "$at29"
  assert_equal "$at30" 0
  @get at31 "$output" '.resolver.registry."jq".installer_path'
  assert_equal "$at31" null
}

@test "toolchain__with_scripts: a tool a plugin provisions needs no scripts" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"script":{"cursor-agent":{"version":"1.0.0"}}}' /repo)"

  @arr at32 cursor-agent
  run toolchain__with_scripts "$registered" "$at32" "" "" /proj/scripts
  @get at33 "$output" '.errors'
  @len at34 "$at33"
  assert_equal "$at34" 0
  @get at35 "$output" '.resolver.registry."cursor-agent".installer_path'
  assert_equal "$at35" null
}

@test "toolchain__with_need: the need is recorded on the tool" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"cargo-binstall":{"eza":{"version":"0.23.4"}}}' /repo)"

  run toolchain__with_need "$registered" eza cargo-binstall
  @get at36 "$output" '.registry."eza".needs'
  @join at37 "$at36" ","
  assert_equal "$at37" cargo-binstall
}

@test "toolchain__with_need: a need already recorded is not recorded twice" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"cargo-binstall":{"eza":{"version":"0.23.4"}}}' /repo)"
  once="$(toolchain__with_need "$registered" eza cargo-binstall)"

  run toolchain__with_need "$once" eza cargo-binstall
  @get at38 "$output" '.registry."eza".needs'
  @join at39 "$at38" ","
  assert_equal "$at39" cargo-binstall
}

@test "toolchain__row: the tool's entry comes back field by field" {
  registered="$(toolchain__with_lock "$RESOLVER" '{"npm":{"puppeteer-core":{"version":"25.9.0"}}}' /repo)"

  run toolchain__row "$registered" puppeteer-core
  @get at40 "$output" '.tool'
  assert_equal "$at40" puppeteer-core
  @get at41 "$output" '.channel'
  assert_equal "$at41" npm
  @get at42 "$output" '.version'
  assert_equal "$at42" 25.9.0
  @get at43 "$output" '.origin_dir'
  assert_equal "$at43" /repo
  @get at44 "$output" '.entry.version'
  assert_equal "$at44" 25.9.0
}

@test "toolchain__row: a tool nothing registered leaves every field of its row null" {
  run toolchain__row "$RESOLVER" no-such-tool
  @get at45 "$output" '.tool'
  assert_equal "$at45" no-such-tool
  @get at46 "$output" '.channel'
  assert_equal "$at46" null
  @get at47 "$output" '.version'
  assert_equal "$at47" null
}

@test "toolchain__channel_needs: only the tools whose channel names a dependency come back" {
  registered="$(toolchain__with_lock "$RESOLVER" \
    '{"cargo-binstall":{"eza":{"version":"0.23.4"}},"system":{"jq":{"version":"1.7.1"}}}' \
    /repo
  )"
  @obj at48 '.dependency' cargo-binstall
  @set registered "$registered" '.channels."cargo-binstall"' "$at48"

  run toolchain__channel_needs "$registered"
  @len at49 "$output"
  assert_equal "$at49" 1
  @get at50 "$output" '.[0].tool'
  assert_equal "$at50" eza
  @get at51 "$output" '.[0].dependency'
  assert_equal "$at51" cargo-binstall
}
