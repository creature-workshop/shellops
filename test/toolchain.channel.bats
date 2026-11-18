#!/usr/bin/env bats
# Covers lib/toolchain/channel.sh: the channel kind, the eight channels
# shellops ships beside their modules under lib, and a plugin loaded from a fixture
# answering each method over a tool and its lock entry, by its name and by
# the alias it declares.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/toolchain/channel.sh"
}

load_fixture_channel() {
  cp "$TEST_DIR/fixtures/toolchain/demo.channel.op.sh" "$BATS_TEST_TMPDIR/"
  toolchain__channel__load_all "$BATS_TEST_TMPDIR"
}

entry() {
  @obj __entry__out '.version' 1.2.3 '.marker' "$BATS_TEST_TMPDIR/marker"
  println "$__entry__out"
}

@test "toolchain__channel__names: every channel plugin under lib, the eight shipped ones" {
  run toolchain__channel__names
  assert_success
  @len count "$output"
  assert_equal "$count" "$(find "$SHELLOPS_DIR/lib" -name '*.channel.op.sh' | wc -l)"
  for name in cargo-binstall cargo-install flatpak git go-install npm script system; do
    assert_output --partial "\"$name\""
  done
}

@test "every shipped channel plugin answers the required methods, install_tool and uninstall_tool" {
  __missing=""
  @join joined "$(toolchain__channel__names)" ' '
  for __name in $joined; do
    for __method in install_tool uninstall_tool; do
      command -v "$(kinds__fn "$__name" "$__method")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__method"
    done
  done
  assert_equal "$__missing" ""
}

@test "toolchain__channel__known_names: the plugin names, then local as the script channel's alias" {
  run toolchain__channel__known_names
  assert_output --partial '"local"'
  assert_equal "$(toolchain__channel__plugin_of local)" script
  assert_equal "$(toolchain__channel__known local)" true
  assert_equal "$(toolchain__channel__known nope)" false
}

@test "toolchain__channel__load_all: a root that is no directory holds no plugins" {
  run toolchain__channel__load_all "$BATS_TEST_TMPDIR/absent"
  assert_success
  run toolchain__channel__known demo
  assert_output false
}

@test "toolchain__channel__load: refuses a plugin missing a required method, naming it" {
  @channel.gappy() {
    @install_tool() { :; }
  }
  run toolchain__channel__load gappy
  assert_failure
  assert_output --partial "channel gappy missing required role(s): uninstall_tool"
}

@test "toolchain__channel__load: a plugin loaded twice records its alias once" {
  load_fixture_channel
  before="$__toolchain__channel__ALIASES"
  toolchain__channel__load demo
  assert_equal "$__toolchain__channel__ALIASES" "$before"
}

@test "toolchain__channel__summary: the cargo-binstall channel and the cargo-binstall tool plugin each summarise themselves" {
  assert_equal "$(toolchain__tool__registered cargo-binstall)" true

  run toolchain__channel__summary cargo-binstall
  assert_output "Rust crates from their prebuilt binaries, with cargo binstall or from the release archive."

  run toolchain__tool__summary cargo-binstall
  assert_output "cargo binstall, which installs a Rust crate from its prebuilt binary."
}

@test "toolchain__channel__summary: what the channel installs, in one line, by name or alias" {
  load_fixture_channel
  run toolchain__channel__summary demo
  assert_output "A demo channel."
  run toolchain__channel__summary demo-alias
  assert_output "A demo channel."
}

@test "toolchain__channel__install_tool / uninstall_tool: the methods run by name over the tool and its entry" {
  load_fixture_channel

  run toolchain__channel__install_tool demo-alias mytool "$(entry)"
  assert_success
  assert_output "installed mytool 1.2.3"
  [ -f "$BATS_TEST_TMPDIR/marker" ]

  run toolchain__channel__uninstall_tool demo mytool "$(entry)"
  assert_success
  assert_output "uninstalled mytool 1.2.3"
  [ ! -f "$BATS_TEST_TMPDIR/marker" ]
}

@test "toolchain__channel__probe / activate: as the plugin judges, and what it records" {
  load_fixture_channel
  run toolchain__channel__probe demo mytool "$(entry)"
  assert_output false

  toolchain__channel__install_tool demo mytool "$(entry)" > /dev/null
  run toolchain__channel__probe demo-alias mytool "$(entry)"
  assert_output true

  run toolchain__channel__activate demo mytool "$(entry)"
  assert_output "activated mytool 1.2.3"
}

@test "toolchain__channel__answers: false for an unknown name or a method left out, true for one the plugin has" {
  run toolchain__channel__answers demo probe
  assert_output false

  load_fixture_channel
  run toolchain__channel__answers demo-alias probe
  assert_output true

  @channel.lean() {
    @install_tool() { :; }
    @uninstall_tool() { :; }
  }
  toolchain__channel__load lean
  run toolchain__channel__answers lean probe
  assert_output false
}

@test "toolchain__channel__dependency / dependency_default: what the channel declares, nothing when it declares none" {
  load_fixture_channel
  assert_equal "$(toolchain__channel__dependency demo)" demo-dep
  @get channel "$(toolchain__channel__dependency_default demo-alias)" '.channel'
  assert_equal "$channel" system
  assert_equal "$(toolchain__channel__dependency system)" ""
  assert_equal "$(toolchain__channel__dependency_default system)" ""
}

@test "toolchain__channel__table: one row per name and alias, carrying the dependency and its default" {
  load_fixture_channel
  table="$(toolchain__channel__table)"
  @get dependency "$table" '.demo.dependency'
  assert_equal "$dependency" demo-dep
  @get demo_dependency "$table" '."demo-alias".dependency'
  assert_equal "$demo_dependency" demo-dep
  @get version "$table" '."demo-alias".dependency_default.version'
  assert_equal "$version" 1.0.0
  @get npm_dependency "$table" '.npm.dependency'
  assert_equal "$npm_dependency" node
  @get channel "$table" '."cargo-binstall".dependency_default.channel'
  assert_equal "$channel" cargo-install
  @get system "$table" '.system'
  @len count "$system"
  assert_equal "$count" 0
  @get table_local "$table" '.local'
  @len count "$table_local"
  assert_equal "$count" 0
}

@test "toolchain__channel__installed: the channel is a tool, installed as it says, or as its dependency on PATH says, or always" {
  load_fixture_channel
  assert_equal "$(toolchain__channel__installed demo)" false
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/bin/demo-dep"
  chmod +x "$BATS_TEST_TMPDIR/bin/demo-dep"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run toolchain__channel__installed demo-alias
  assert_output true

  assert_equal "$(toolchain__channel__installed script)" true
  assert_equal "$(toolchain__channel__installed local)" true

  @channel.picky() {
    @install_tool() { :; }
    @uninstall_tool() { :; }
    @dependency() { printf 'sh\n'; }
    @installed() { @false __installed__out; println "$__installed__out"; }
  }
  toolchain__channel__load picky
  assert_equal "$(toolchain__channel__installed picky)" false
}

@test "toolchain__channel__assert_installed: quiet when installed, else names the dependency and what installs it" {
  load_fixture_channel
  run toolchain__channel__assert_installed script
  assert_success
  refute_output

  run toolchain__channel__assert_installed demo
  assert_failure
  assert_output --partial "channel demo needs demo-dep; install with ops install demo-dep"
}

@test "toolchain__channel__install_tool: an unknown channel is refused, naming the known ones" {
  run toolchain__channel__install_tool nope mytool "$(entry)"
  assert_failure
  assert_output --partial "Unknown channel: nope"
  assert_output --partial "script"
}

@test "the shipped channels declare what ops install relies on: probes, the script alias, and each dependency" {
  assert_equal "$(toolchain__channel__answers system probe)" true
  assert_equal "$(toolchain__channel__answers npm probe)" true
  assert_equal "$(toolchain__channel__answers script probe)" true
  assert_equal "$(toolchain__channel__answers local activate)" true
  assert_equal "$(toolchain__channel__answers cargo-install probe)" false
  assert_equal "$(toolchain__channel__dependency cargo-install)" rustup
  assert_equal "$(toolchain__channel__dependency cargo-binstall)" cargo-binstall
  assert_equal "$(toolchain__channel__dependency go-install)" go
  assert_equal "$(toolchain__channel__dependency npm)" node
}
