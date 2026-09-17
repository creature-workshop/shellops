#!/usr/bin/env bats
# Covers lib/claude_code: the pinned install into the tools home, `claude`
# linked to the native binary the package carries and on the recorded PATH,
# and the uninstall. The npm the install runs is a fixture that lays the
# package down without reaching the registry.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/claude_code/api.sh"
  import "$SHELLOPS_DIR/lib/claude_code/fixtures.sh"

  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export CLAUDE_CODE_HOME="$BATS_TEST_TMPDIR/tools/claude-code"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  VERSION="$(claude_code__fixture_version)"
  PATH="$(claude_code__fixture_npm "$BATS_TEST_TMPDIR/npm"):$PATH"
  export PATH
}

# An npm the registry, or the network, refused.
refuse_install() {
  npm() { return 1; }
}

@test "claude_code__install_dir: the version's own prefix under the home" {
  run claude_code__install_dir "$VERSION"
  assert_success
  assert_output "$CLAUDE_CODE_HOME/claude-code-$VERSION"
}

@test "claude_code__installed: false until claude is linked in the version's bin dir, then true" {
  [ "$(claude_code__installed "$VERSION")" = false ]
  mkdir -p "$CLAUDE_CODE_HOME/claude-code-$VERSION/bin"
  printf '#!/bin/sh\n' > "$CLAUDE_CODE_HOME/claude-code-$VERSION/bin/claude"
  chmod +x "$CLAUDE_CODE_HOME/claude-code-$VERSION/bin/claude"
  [ "$(claude_code__installed "$VERSION")" = true ]
}

@test "claude_code__install: without a version it fails, since ops.lock is the one pin" {
  run claude_code__install ""
  assert_failure
  assert_output --partial "ops.lock pins it"
}

@test "claude_code__install: installs the package into the tools home and claude answers the pinned version" {
  run claude_code__install "$VERSION"
  assert_success
  assert_output --partial "claude-code $VERSION ready"

  [ "$(claude_code__installed "$VERSION")" = true ]
  run "$CLAUDE_CODE_HOME/claude-code-$VERSION/bin/claude" --version
  assert_output "$VERSION (Claude Code)"
}

@test "claude_code__install: links claude to the package's binary by a relative path" {
  claude_code__install "$VERSION"

  run readlink "$CLAUDE_CODE_HOME/claude-code-$VERSION/bin/claude"
  assert_output "../node_modules/@anthropic-ai/claude-code/bin/claude.exe"
}

@test "claude_code__install: puts the bin dir on PATH for this shell and every later one" {
  claude_code__install "$VERSION"

  run claude --version
  assert_success
  assert_output "$VERSION (Claude Code)"
  grep -q "claude-code-$VERSION/bin" "$PROJ/.ops/cache/env.sh"
}

@test "claude_code__install: a version already installed is only put on PATH" {
  claude_code__install "$VERSION"
  refuse_install

  run claude_code__install "$VERSION"
  assert_success
  assert_output --partial "already installed"
  [ "$(claude_code__installed "$VERSION")" = true ]
}

@test "claude_code__install: an install npm refused leaves the tool uninstalled" {
  refuse_install

  run claude_code__install "$VERSION"
  assert_failure
  [ "$(claude_code__installed "$VERSION")" = false ]
}

@test "claude_code__uninstall: removes the version from the tools home" {
  claude_code__install "$VERSION"

  claude_code__uninstall "$VERSION"
  [ ! -d "$CLAUDE_CODE_HOME/claude-code-$VERSION" ]
  [ "$(claude_code__installed "$VERSION")" = false ]
}
