#!/usr/bin/env bats
# Covers lib/node/packages.sh: where an npm-channel tool's package is kept and
# found, the install's idempotence, and the shim a CLI gets. Nothing here
# reaches npm.
#
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# shellcheck disable=SC2016  # shim and stub text is written and asserted unexpanded

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/node/api.sh"

  export NODE_PACKAGES_HOME="$BATS_TEST_TMPDIR/packages"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
}

# A package of the given version under a tool's home, as npm leaves it.
#
# args:
#   $1  The tool
#   $2  The package
#   $3  The version
install_fixture() {
  mkdir -p "$NODE_PACKAGES_HOME/$1/node_modules/$2"
  @obj __install_fixture__out '.name' "$2" '.version' "$3"
  println "$__install_fixture__out" > "$NODE_PACKAGES_HOME/$1/node_modules/$2/package.json"
}

stub_npm() {
  function command() { return 0; }
  function npm() { echo "ran npm $*"; }
  export -f command npm
}

@test "package_home: derives from SHELLOPS_TOOLS_HOME" {
  unset NODE_PACKAGES_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run node__package_home puppeteer-core
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/node-packages/puppeteer-core"
}

@test "package_home: NODE_PACKAGES_HOME wins" {
  run node__package_home puppeteer-core
  assert_success
  assert_output "$BATS_TEST_TMPDIR/packages/puppeteer-core"
}

@test "package_home: requires a tool" {
  run node__package_home
  assert_failure
}

@test "package_modules: is the home's node_modules" {
  run node__package_modules puppeteer-core
  assert_success
  assert_output "$BATS_TEST_TMPDIR/packages/puppeteer-core/node_modules"
}

@test "package_version: reads the installed package's version" {
  install_fixture puppeteer-core puppeteer-core 25.9.0

  run node__package_version puppeteer-core puppeteer-core
  assert_success
  assert_output "25.9.0"
}

@test "package_version: prints nothing when nothing is installed" {
  run node__package_version puppeteer-core puppeteer-core
  assert_success
  assert_output ""
}

@test "package_installed: true for the pinned version, false for another or none" {
  assert_equal "$(node__package_installed puppeteer-core puppeteer-core 25.9.0)" false
  install_fixture puppeteer-core puppeteer-core 24.0.0
  assert_equal "$(node__package_installed puppeteer-core puppeteer-core 25.9.0)" false
  install_fixture puppeteer-core puppeteer-core 25.9.0
  assert_equal "$(node__package_installed puppeteer-core puppeteer-core 25.9.0)" true
}

@test "package_install: prefix-installs the pinned package under the tool's home" {
  stub_npm

  run node__package_install puppeteer-core puppeteer-core 25.9.0
  assert_success
  assert_output --partial "ran npm install --prefix $NODE_PACKAGES_HOME/puppeteer-core"
  assert_output --partial "puppeteer-core@25.9.0"
}

@test "package_install: installs the package under the tool's name when they differ" {
  stub_npm

  run node__package_install tsc typescript 5.9.2
  assert_success
  assert_output --partial "--prefix $NODE_PACKAGES_HOME/tsc"
  assert_output --partial "typescript@5.9.2"
}

@test "package_install: skips when the pinned version is already there" {
  install_fixture puppeteer-core puppeteer-core 25.9.0
  stub_npm

  run node__package_install puppeteer-core puppeteer-core 25.9.0
  assert_success
  assert_output --partial "already installed"
  refute_output --partial "ran npm"
}

@test "package_install: replaces another version" {
  install_fixture puppeteer-core puppeteer-core 24.0.0
  stub_npm

  run node__package_install puppeteer-core puppeteer-core 25.9.0
  assert_success
  assert_output --partial "puppeteer-core@25.9.0"
}

@test "package_install: fails with a node hint when npm is missing" {
  no_tools_installed
  function npm() { echo "ran npm $*"; }
  export -f command npm

  run node__package_install puppeteer-core puppeteer-core 25.9.0
  assert_failure
  assert_output --partial "npm is not installed"
  refute_output --partial "ran npm"
}

@test "package_install: requires a tool, a package and a version" {
  run node__package_install puppeteer-core puppeteer-core
  assert_failure
}

@test "package_uninstall: removes the home" {
  install_fixture puppeteer-core puppeteer-core 25.9.0

  run node__package_uninstall puppeteer-core
  assert_success
  [ ! -d "$NODE_PACKAGES_HOME/puppeteer-core" ]
}

@test "package_uninstall: nothing installed is nothing to remove" {
  run node__package_uninstall puppeteer-core
  assert_success
  assert_output --partial "nothing to remove"
}

@test "package_shim: writes a shim of the tool's name that runs the script through node" {
  run node__package_shim vercel vercel dist/vc.js
  assert_success

  shim="$NODE_PACKAGES_HOME/vercel/bin/vercel"
  [ -x "$shim" ]
  grep -qF 'exec node "$(dirname "$0")/../node_modules/vercel/dist/vc.js" "$@"' "$shim"
  run ! grep -qF "$NODE_PACKAGES_HOME" "$shim"
}

# A node on PATH that prints the script it was asked to run, so a shim's
# resolution can be read without running anything.
stub_node_on_path() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "node ran $1"\n' > "$BATS_TEST_TMPDIR/bin/node"
  chmod +x "$BATS_TEST_TMPDIR/bin/node"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "package_shim: still finds its script after the home moves" {
  node__package_shim vercel vercel dist/vc.js
  mkdir -p "$NODE_PACKAGES_HOME/vercel/node_modules/vercel/dist"
  stub_node_on_path

  mv "$NODE_PACKAGES_HOME" "$BATS_TEST_TMPDIR/moved"

  run "$BATS_TEST_TMPDIR/moved/vercel/bin/vercel" --version
  assert_success
  assert_output "node ran $BATS_TEST_TMPDIR/moved/vercel/bin/../node_modules/vercel/dist/vc.js"
}

@test "package_shim: records the shim's directory for warm runs" {
  node__package_shim vercel vercel dist/vc.js

  grep -qF "$NODE_PACKAGES_HOME/vercel/bin" "$PROJ/.ops/cache/env.sh"
}
