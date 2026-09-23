#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/node/api.sh"
}

@test "package_manager: reads pnpm from pnpm-lock.yaml" {
  touch "$BATS_TEST_TMPDIR/pnpm-lock.yaml"

  run node__package_manager "$BATS_TEST_TMPDIR"
  assert_success
  assert_output "pnpm"
}

@test "package_manager: reads yarn from yarn.lock" {
  touch "$BATS_TEST_TMPDIR/yarn.lock"

  run node__package_manager "$BATS_TEST_TMPDIR"
  assert_success
  assert_output "yarn"
}

@test "package_manager: reads npm from package-lock.json" {
  touch "$BATS_TEST_TMPDIR/package-lock.json"

  run node__package_manager "$BATS_TEST_TMPDIR"
  assert_success
  assert_output "npm"
}

@test "package_manager: fails with a lockfile hint when none is present" {
  run node__package_manager "$BATS_TEST_TMPDIR"
  assert_failure
  assert_output --partial "No lockfile found"
  assert_output --partial "reproducible"
}

@test "package_manager: requires a project dir" {
  run node__package_manager
  assert_failure
}

@test "install_deps: pnpm installs against a frozen lockfile" {
  touch "$BATS_TEST_TMPDIR/pnpm-lock.yaml"
  function pnpm() { echo "ran pnpm $*"; }
  export -f pnpm

  run node__install_deps "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "ran pnpm install --frozen-lockfile"
}

@test "install_deps: yarn installs against a frozen lockfile" {
  touch "$BATS_TEST_TMPDIR/yarn.lock"
  function yarn() { echo "ran yarn $*"; }
  export -f yarn

  run node__install_deps "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "ran yarn install --frozen-lockfile"
}

@test "install_deps: npm installs via ci" {
  touch "$BATS_TEST_TMPDIR/package-lock.json"
  function npm() { echo "ran npm $*"; }
  export -f npm

  run node__install_deps "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "ran npm ci"
}

@test "install_deps: fails without a lockfile before touching any package manager" {
  function pnpm() { echo "ran pnpm $*"; }
  function npm() { echo "ran npm $*"; }
  export -f pnpm npm

  run node__install_deps "$BATS_TEST_TMPDIR"
  assert_failure
  refute_output --partial "ran pnpm"
  refute_output --partial "ran npm"
}

@test "run_script: runs the script through the project's package manager" {
  touch "$BATS_TEST_TMPDIR/pnpm-lock.yaml"
  function pnpm() { echo "ran pnpm $*"; }
  export -f pnpm

  run node__run_script "$BATS_TEST_TMPDIR" lint
  assert_success
  assert_output --partial "ran pnpm run lint"
}

@test "run_script: requires a script name" {
  run node__run_script "$BATS_TEST_TMPDIR"
  assert_failure
}

@test "lint/build: delegate to their package.json scripts" {
  touch "$BATS_TEST_TMPDIR/package-lock.json"
  function npm() { echo "ran npm $*"; }
  export -f npm

  run node__lint "$BATS_TEST_TMPDIR"
  assert_output --partial "ran npm run lint"

  run node__build "$BATS_TEST_TMPDIR"
  assert_output --partial "ran npm run build"
}

@test "prepare_package_manager: enables corepack then installs the project pin" {
  echo '{"packageManager": "pnpm@10.33.3"}' > "$BATS_TEST_TMPDIR/package.json"
  function corepack() { echo "ran corepack $* prompt=$COREPACK_ENABLE_DOWNLOAD_PROMPT"; }
  export -f corepack

  run node__prepare_package_manager "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "ran corepack enable prompt=0"
  assert_output --partial "ran corepack install prompt=0"
}

@test "prepare_package_manager: keeps the bundled npm when package.json pins nothing" {
  echo '{"name": "unpinned"}' > "$BATS_TEST_TMPDIR/package.json"
  function corepack() { echo "ran corepack $*"; }
  export -f corepack

  run node__prepare_package_manager "$BATS_TEST_TMPDIR"
  assert_success
  assert_output --partial "keeping the bundled npm"
  refute_output --partial "ran corepack"
}

@test "prepare_package_manager: tolerates a project with no package.json" {
  function corepack() { echo "ran corepack $*"; }
  export -f corepack

  run node__prepare_package_manager "$BATS_TEST_TMPDIR"
  assert_success
  refute_output --partial "ran corepack"
}

@test "assert_node: succeeds quietly when node is on PATH" {
  function command() { return 0; }
  export -f command

  run node__assert_node
  assert_success
  assert_output ""
}

@test "assert_node: fails with an ops.lock hint when missing" {
  function command() { return 1; }
  export -f command

  run node__assert_node
  assert_failure
  assert_output --partial "node is not installed"
  assert_output --partial "shell/ops install node"
  assert_output --partial '"script"'
}

@test "fnm_asset_name: picks the linux asset on x86_64" {
  function xplat__os() { echo "linux"; }
  function xplat__arch_uname() { echo "x86_64"; }
  export -f xplat__os xplat__arch_uname

  run __node__fnm_asset_name
  assert_success
  assert_output "fnm-linux.zip"
}

@test "fnm_asset_name: picks the arm64 asset on aarch64" {
  function xplat__os() { echo "linux"; }
  function xplat__arch_uname() { echo "aarch64"; }
  export -f xplat__os xplat__arch_uname

  run __node__fnm_asset_name
  assert_success
  assert_output "fnm-arm64.zip"
}

@test "fnm_asset_name: picks the macos asset regardless of arch" {
  function xplat__os() { echo "darwin"; }
  function xplat__arch_uname() { echo "aarch64"; }
  export -f xplat__os xplat__arch_uname

  run __node__fnm_asset_name
  assert_success
  assert_output "fnm-macos.zip"
}

@test "fnm_home: derives from SHELLOPS_TOOLS_HOME" {
  unset NODE_FNM_HOME
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"

  run __node__fnm_home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/fnm"
}

@test "install_node: installs and defaults the version through fnm" {
  function command() { return 0; }
  function fnm() { echo "ran fnm $* dir=$FNM_DIR"; }
  function node() { echo "v24.20.0"; }
  function self__add_persistent_path() { echo "persisted $1"; }
  export -f command fnm node self__add_persistent_path
  export NODE_FNM_HOME="$BATS_TEST_TMPDIR/fnm"

  run node__install_node "24.20.0"
  assert_success
  assert_output --partial "ran fnm install 24.20.0 dir=$NODE_FNM_HOME"
  assert_output --partial "ran fnm default 24.20.0 dir=$NODE_FNM_HOME"
  assert_output --partial "persisted $NODE_FNM_HOME/aliases/default/bin"
}

@test "install_node: refuses to run without fnm" {
  function command() { return 1; }
  function fnm() { echo "ran fnm $*"; }
  export -f command fnm

  run node__install_node "24.20.0"
  assert_failure
  refute_output --partial "ran fnm"
}

@test "assert_fnm: fails with an ops.lock hint when missing" {
  function command() { return 1; }
  export -f command

  run node__assert_fnm
  assert_failure
  assert_output --partial "fnm is not installed"
  assert_output --partial "shell/ops install fnm"
}

@test "assert_npm: fails with a node hint when missing" {
  function command() { return 1; }
  export -f command

  run node__assert_npm
  assert_failure
  assert_output --partial "npm is not installed"
  assert_output --partial "shell/ops install node"
}

# An fnm home holding one installed version, with aliases/default pointing at
# it the way `fnm default` leaves it: by absolute path.
#
# args:
#   $1  The fnm home
#   $2  The version
fnm_home_fixture() {
  mkdir -p "$1/node-versions/v$2/installation/bin" "$1/aliases"
  printf '#!/bin/sh\necho "v%s"\n' "$2" > "$1/node-versions/v$2/installation/bin/node"
  chmod +x "$1/node-versions/v$2/installation/bin/node"
  ln -s "$1/node-versions/v$2/installation" "$1/aliases/default"
}

@test "relink_default_alias: makes fnm's absolute default alias relative to the home" {
  export NODE_FNM_HOME="$BATS_TEST_TMPDIR/fnm"
  fnm_home_fixture "$NODE_FNM_HOME" 24.20.0

  __node__relink_default_alias

  [ "$(readlink "$NODE_FNM_HOME/aliases/default")" = "../node-versions/v24.20.0/installation" ]
}

@test "relink_default_alias: the alias still resolves after the home moves" {
  export NODE_FNM_HOME="$BATS_TEST_TMPDIR/fnm"
  fnm_home_fixture "$NODE_FNM_HOME" 24.20.0
  __node__relink_default_alias

  mv "$NODE_FNM_HOME" "$BATS_TEST_TMPDIR/moved"

  run "$BATS_TEST_TMPDIR/moved/aliases/default/bin/node" --version
  assert_success
  assert_output "v24.20.0"
}

@test "relink_default_alias: leaves a missing alias alone" {
  export NODE_FNM_HOME="$BATS_TEST_TMPDIR/fnm"
  mkdir -p "$NODE_FNM_HOME/aliases"

  run __node__relink_default_alias
  assert_success
  [ ! -e "$NODE_FNM_HOME/aliases/default" ]
}

@test "relink_default_alias: leaves an alias pointing outside the home alone" {
  export NODE_FNM_HOME="$BATS_TEST_TMPDIR/fnm"
  mkdir -p "$NODE_FNM_HOME/aliases" "$BATS_TEST_TMPDIR/elsewhere"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$NODE_FNM_HOME/aliases/default"

  __node__relink_default_alias

  [ "$(readlink "$NODE_FNM_HOME/aliases/default")" = "$BATS_TEST_TMPDIR/elsewhere" ]
}

@test "install_node: relinks the default alias after fnm sets it" {
  export NODE_FNM_HOME="$BATS_TEST_TMPDIR/fnm"
  export PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  function node__assert_fnm() { return 0; }
  function fnm() { [ "$1" = default ] && fnm_home_fixture "$NODE_FNM_HOME" 24.20.0; return 0; }
  export -f node__assert_fnm fnm fnm_home_fixture

  run node__install_node 24.20.0
  assert_success
  assert_output --partial "node v24.20.0 ready"
  [ "$(readlink "$NODE_FNM_HOME/aliases/default")" = "../node-versions/v24.20.0/installation" ]
}
