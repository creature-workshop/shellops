#!/usr/bin/env bats
# Covers lib/cursor_agent: the package URL for this platform, the pinned
# install into the tools home with `agent` on the recorded PATH, and the
# uninstall. The download is a stub that hands over a fixture package.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/cursor_agent/api.sh"
  import "$SHELLOPS_DIR/lib/cursor_agent/fixtures.sh"

  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export CURSOR_AGENT_HOME="$BATS_TEST_TMPDIR/tools/cursor-agent"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"

  VERSION="$(cursor_agent__fixture_version)"
  PACKAGE="$(cursor_agent__fixture_package "$BATS_TEST_TMPDIR/package")"
}

# A download that hands over the fixture package whatever the URL.
serve_package() {
  http__download() { cp "$PACKAGE" "$2"; }
}

# A download the network refused.
refuse_download() {
  http__download() { return 1; }
}

@test "cursor_agent__tarball_url: names the version, the platform and Cursor's package on this host" {
  case "$(uname -m)" in
    x86_64) arch=x64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) skip "no Cursor build for $(uname -m)" ;;
  esac
  case "$(uname -s)" in
    Darwin) os=darwin ;;
    *) os=linux ;;
  esac

  run cursor_agent__tarball_url "$VERSION"
  assert_success
  assert_output "https://downloads.cursor.com/lab/$VERSION/$os/$arch/agent-cli-package.tar.gz"
}

@test "cursor_agent__installed: false until agent is linked in the version's bin dir, then true" {
  [ "$(cursor_agent__installed "$VERSION")" = false ]
  mkdir -p "$CURSOR_AGENT_HOME/cursor-agent-$VERSION/bin"
  printf '#!/bin/sh\n' > "$CURSOR_AGENT_HOME/cursor-agent-$VERSION/bin/agent"
  chmod +x "$CURSOR_AGENT_HOME/cursor-agent-$VERSION/bin/agent"
  [ "$(cursor_agent__installed "$VERSION")" = true ]
}

@test "cursor_agent__install: without a version it fails, since ops.lock is the one pin" {
  run cursor_agent__install ""
  assert_failure
  assert_output --partial "ops.lock pins it"
}

@test "cursor_agent__install: unpacks the package into the tools home and agent answers the pinned version" {
  serve_package

  run cursor_agent__install "$VERSION"
  assert_success
  assert_output --partial "cursor-agent $VERSION ready"

  [ "$(cursor_agent__installed "$VERSION")" = true ]
  [ -f "$CURSOR_AGENT_HOME/cursor-agent-$VERSION/1.index.js" ]
  run "$CURSOR_AGENT_HOME/cursor-agent-$VERSION/bin/agent" --version
  assert_output "$VERSION"
  run "$CURSOR_AGENT_HOME/cursor-agent-$VERSION/bin/cursor-agent" --version
  assert_output "$VERSION"
}

@test "cursor_agent__install: puts the bin dir on PATH for this shell and every later one" {
  serve_package

  cursor_agent__install "$VERSION"
  run agent --version
  assert_success
  assert_output "$VERSION"
  grep -q "cursor-agent-$VERSION/bin" "$PROJ/.ops/cache/env.sh"
}

@test "cursor_agent__install: a version already installed is only put on PATH" {
  serve_package
  cursor_agent__install "$VERSION"
  refuse_download

  run cursor_agent__install "$VERSION"
  assert_success
  assert_output --partial "already installed"
  [ "$(cursor_agent__installed "$VERSION")" = true ]
}

@test "cursor_agent__install: a download the network refused installs nothing" {
  refuse_download

  run cursor_agent__install "$VERSION"
  assert_failure
  [ "$(cursor_agent__installed "$VERSION")" = false ]
}

@test "cursor_agent__uninstall: removes the version from the tools home" {
  serve_package
  cursor_agent__install "$VERSION"

  cursor_agent__uninstall "$VERSION"
  [ ! -d "$CURSOR_AGENT_HOME/cursor-agent-$VERSION" ]
  [ "$(cursor_agent__installed "$VERSION")" = false ]
}
