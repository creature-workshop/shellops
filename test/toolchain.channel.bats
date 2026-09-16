#!/usr/bin/env bats
# Covers lib/toolchain/channel.sh: the channel kind, the six channels
# shellops ships under plugins/channels, and a plugin loaded from a fixture
# answering each role over a tool and its lock entry, by its name and by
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
  @obj '.version' 1.2.3 '.marker' "$BATS_TEST_TMPDIR/marker"
}

@test "toolchain__channel__names: every channel plugin under plugins/channels, the six shipped ones" {
  run toolchain__channel__names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/plugins/channels" -name '*.channel.op.sh' | wc -l)"
  for name in cargo-binstall cargo-install go-install npm script system; do
    assert_output --partial "\"$name\""
  done
}

@test "every shipped channel plugin answers the required roles, install and uninstall" {
  __missing=""
  for __name in $(@join "$(toolchain__channel__names)" ' '); do
    for __role in install uninstall; do
      command -v "$(kinds_fn "$__name" "$__role")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__role"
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

@test "toolchain__channel__load: refuses a plugin missing a required role, naming it" {
  @channel.gappy() {
    @install() { :; }
  }
  run toolchain__channel__load gappy
  assert_failure
  assert_output --partial "channel gappy missing required role(s): uninstall"
}

@test "toolchain__channel__load: a plugin loaded twice records its alias once" {
  load_fixture_channel
  before="$__toolchain__channel__ALIASES"
  toolchain__channel__load demo
  assert_equal "$__toolchain__channel__ALIASES" "$before"
}

@test "toolchain__channel__summary: what the channel installs, in one line, by name or alias" {
  load_fixture_channel
  run toolchain__channel__summary demo
  assert_output "A demo channel."
  run toolchain__channel__summary demo-alias
  assert_output "A demo channel."
}

@test "toolchain__channel__install / uninstall: the roles run by name over the tool and its entry" {
  load_fixture_channel

  run toolchain__channel__install demo-alias mytool "$(entry)"
  assert_success
  assert_output "installed mytool 1.2.3"
  [ -f "$BATS_TEST_TMPDIR/marker" ]

  run toolchain__channel__uninstall demo mytool "$(entry)"
  assert_success
  assert_output "uninstalled mytool 1.2.3"
  [ ! -f "$BATS_TEST_TMPDIR/marker" ]
}

@test "toolchain__channel__probe / activate: as the plugin judges, and what it records" {
  load_fixture_channel
  run toolchain__channel__probe demo mytool "$(entry)"
  assert_output false

  toolchain__channel__install demo mytool "$(entry)" > /dev/null
  run toolchain__channel__probe demo-alias mytool "$(entry)"
  assert_output true

  run toolchain__channel__activate demo mytool "$(entry)"
  assert_output "activated mytool 1.2.3"
}

@test "toolchain__channel__answers: false for an unknown name or a role left out, true for one the plugin has" {
  run toolchain__channel__answers demo probe
  assert_output false

  load_fixture_channel
  run toolchain__channel__answers demo-alias probe
  assert_output true

  @channel.lean() {
    @install() { :; }
    @uninstall() { :; }
  }
  toolchain__channel__load lean
  run toolchain__channel__answers lean probe
  assert_output false
}

@test "toolchain__channel__dependency / dependency_default: what the channel declares, nothing when it declares none" {
  load_fixture_channel
  assert_equal "$(toolchain__channel__dependency demo)" demo-dep
  assert_equal "$(@get "$(toolchain__channel__dependency_default demo-alias)" '.channel')" system
  assert_equal "$(toolchain__channel__dependency system)" ""
  assert_equal "$(toolchain__channel__dependency_default system)" ""
}

@test "toolchain__channel__table: one row per name and alias, carrying the dependency and its default" {
  load_fixture_channel
  table="$(toolchain__channel__table)"
  assert_equal "$(@get "$table" '.demo.dependency')" demo-dep
  assert_equal "$(@get "$table" '."demo-alias".dependency')" demo-dep
  assert_equal "$(@get "$table" '."demo-alias".dependency_default.version')" 1.0.0
  assert_equal "$(@get "$table" '.npm.dependency')" node
  assert_equal "$(@get "$table" '."cargo-binstall".dependency_default.channel')" cargo-install
  assert_equal "$(@len "$(@get "$table" '.system')")" 0
  assert_equal "$(@len "$(@get "$table" '.local')")" 0
}

@test "toolchain__channel__install: an unknown channel is refused, naming the known ones" {
  run toolchain__channel__install nope mytool "$(entry)"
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
