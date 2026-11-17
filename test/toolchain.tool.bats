#!/usr/bin/env bats
# Covers lib/toolchain/tool.sh: the tool kind, the plugins shellops ships
# under lib, and a plugin loaded from a fixture answering each method over a
# lock entry.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/toolchain/tool.sh"
}

load_fixture_tool() {
  cp "$TEST_DIR/fixtures/toolchain/demo.tool.op.sh" "$BATS_TEST_TMPDIR/"
  toolchain__tool__load_all "$BATS_TEST_TMPDIR"
}

requirements() {
  @obj __requirements__out '.version' 1.2.3 '.marker' "$BATS_TEST_TMPDIR/marker"
  println "$__requirements__out"
}

@test "toolchain__tool__names: every tool plugin under lib, cursor-agent, claude-code and terraform among them" {
  run toolchain__tool__names
  assert_success
  @len count "$output"
  assert_equal "$count" "$(find "$SHELLOPS_DIR/lib" -name '*.tool.op.sh' | wc -l)"
  assert_output --partial '"cursor-agent"'
  assert_output --partial '"claude-code"'
  assert_output --partial '"terraform"'
}

@test "every shipped tool plugin answers the required methods, install and uninstall" {
  __missing=""
  @join joined "$(toolchain__tool__names)" ' '
  for __name in $joined; do
    for __method in install uninstall; do
      command -v "$(kinds__fn "$__name" "$__method")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__method"
    done
  done
  assert_equal "$__missing" ""
}

@test "toolchain__tool__installers: includes every tool shellops installs through a plugin of its own" {
  run toolchain__tool__installers
  assert_success
  for __name in cargo-binstall fnm go llvm-strip node rustup tectonic vercel zig; do
    assert_output --partial "\"$__name\""
  done
}

@test "import of lib/toolchain/tool.sh: a second import in one process does not read the plugin files again" {
  unset -f @tool.go
  import "$SHELLOPS_DIR/lib/toolchain/tool.sh"
  run command -v @tool.go
  assert_failure
  run toolchain__tool__registered go
  assert_output true
}

@test "toolchain__tool__load_all: a root that is no directory holds no plugins" {
  run toolchain__tool__load_all "$BATS_TEST_TMPDIR/absent"
  assert_success
  run toolchain__tool__registered demo
  assert_output false
}

@test "toolchain__tool__registered: false before a plugin loads, true after" {
  run toolchain__tool__registered demo
  assert_output false
  load_fixture_tool
  run toolchain__tool__registered demo
  assert_output true
}

@test "toolchain__tool__load: refuses a plugin answering install without uninstall, naming what it lacks" {
  @tool.gappy() {
    @install() { :; }
  }
  run toolchain__tool__load gappy
  assert_failure
  assert_output --partial "tool gappy answers install without uninstall"
}

@test "toolchain__tool__load: a plugin answering neither install nor uninstall loads, carrying methods of its own, and is no installer" {
  @tool.measured() {
    @summary() { printf 'measured\n'; }
    @version() { printf '1.2.3\n'; }
  }
  run toolchain__tool__load measured
  assert_success
  toolchain__tool__load measured
  assert_equal "$(toolchain__tool__registered measured)" true
  assert_equal "$(toolchain__tool__answers measured install)" false
}

@test "toolchain__tool__installers: the plugins answering install, the shipped ones and the demo, never a measured one" {
  load_fixture_tool
  @tool.measured() {
    @summary() { printf 'measured\n'; }
  }
  toolchain__tool__load measured
  run toolchain__tool__installers
  assert_success
  assert_output --partial '"demo"'
  assert_output --partial '"cursor-agent"'
  refute_output --partial '"measured"'
}

@test "toolchain__tool__summary: what the tool is, in one line" {
  load_fixture_tool
  run toolchain__tool__summary demo
  assert_output "A demo tool."
}

@test "toolchain__tool__install / uninstall: the methods run by name over the lock entry" {
  load_fixture_tool

  run toolchain__tool__install demo "$(requirements)"
  assert_success
  assert_output "installed demo 1.2.3"
  [ -f "$BATS_TEST_TMPDIR/marker" ]

  run toolchain__tool__uninstall demo "$(requirements)"
  assert_success
  assert_output "uninstalled demo 1.2.3"
  [ ! -f "$BATS_TEST_TMPDIR/marker" ]
}

@test "toolchain__tool__installed: as the plugin judges" {
  load_fixture_tool
  run toolchain__tool__installed demo "$(requirements)"
  assert_output false

  toolchain__tool__install demo "$(requirements)" > /dev/null
  run toolchain__tool__installed demo "$(requirements)"
  assert_output true
}

@test "toolchain__tool__answers: false for an unregistered name or a method left out, true for one the plugin has" {
  run toolchain__tool__answers demo installed
  assert_output false

  load_fixture_tool
  run toolchain__tool__answers demo installed
  assert_output true

  @tool.lean() {
    @install() { :; }
    @uninstall() { :; }
  }
  toolchain__tool__load lean
  run toolchain__tool__answers lean installed
  assert_output false
}

@test "toolchain__tool__install: an unknown tool is refused, naming the known ones" {
  load_fixture_tool
  run toolchain__tool__install nope "$(requirements)"
  assert_failure
  assert_output --partial "Unknown tool: nope"
  assert_output --partial "demo"
}

@test "cursor-agent: its methods read the pinned version from the lock entry" {
  export CURSOR_AGENT_HOME="$BATS_TEST_TMPDIR/cursor-agent"

  @obj version '.version' 9.9.9
  run toolchain__tool__installed cursor-agent "$version"
  assert_output false

  mkdir -p "$CURSOR_AGENT_HOME/cursor-agent-9.9.9/bin"
  printf '#!/bin/sh\n' > "$CURSOR_AGENT_HOME/cursor-agent-9.9.9/bin/agent"
  chmod +x "$CURSOR_AGENT_HOME/cursor-agent-9.9.9/bin/agent"
  @obj version '.version' 9.9.9
  run toolchain__tool__installed cursor-agent "$version"
  assert_output true
}

@test "claude-code: its methods read the pinned version from the lock entry" {
  export CLAUDE_CODE_HOME="$BATS_TEST_TMPDIR/claude-code"

  run toolchain__tool__summary claude-code
  assert_output --partial "The Claude Code CLI"

  @obj version '.version' 9.9.9
  run toolchain__tool__installed claude-code "$version"
  assert_output false

  mkdir -p "$CLAUDE_CODE_HOME/claude-code-9.9.9/bin"
  printf '#!/bin/sh\n' > "$CLAUDE_CODE_HOME/claude-code-9.9.9/bin/claude"
  chmod +x "$CLAUDE_CODE_HOME/claude-code-9.9.9/bin/claude"
  @obj version '.version' 9.9.9
  run toolchain__tool__installed claude-code "$version"
  assert_output true
}

@test "terraform: its methods read the pinned version from the lock entry" {
  export TERRAFORM_HOME="$BATS_TEST_TMPDIR/terraform"

  run toolchain__tool__summary terraform
  assert_output --partial "Terraform"

  @obj version '.version' 9.9.9
  run toolchain__tool__installed terraform "$version"
  assert_output false

  mkdir -p "$TERRAFORM_HOME/terraform-9.9.9"
  printf '#!/bin/sh\n' > "$TERRAFORM_HOME/terraform-9.9.9/terraform"
  chmod +x "$TERRAFORM_HOME/terraform-9.9.9/terraform"
  @obj version '.version' 9.9.9
  run toolchain__tool__installed terraform "$version"
  assert_output true
}
