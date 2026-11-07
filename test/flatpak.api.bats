#!/usr/bin/env bats
# Covers lib/flatpak/api.sh: what flatpak__installed_version reads out of the
# user installation's listing, the install's idempotence and its version check
# against what Flathub served, the commit an entry can pin, the exports
# directory on PATH, and the uninstall. Nothing here reaches flatpak: a stub
# records every call and answers the listing from a file the test writes.
#
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/flatpak/api.sh"

  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/data"
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export FLATPAK_LISTING="$BATS_TEST_TMPDIR/listing"
  export FLATPAK_CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$FLATPAK_LISTING"
  : > "$FLATPAK_CALLS"
  stub_flatpak
}

# A flatpak that records its arguments and answers `list` from FLATPAK_LISTING.
# An `install` adds the application to the listing at the version
# FLATPAK_SERVES names, as Flathub's current build would.
stub_flatpak() {
  function flatpak() {
    printf '%s\n' "$*" >> "$FLATPAK_CALLS"
    case "$1" in
      list) cat "$FLATPAK_LISTING" ;;
      install) printf '%s\t%s\n' "${*: -1}" "${FLATPAK_SERVES:-0.0.0}" >> "$FLATPAK_LISTING" ;;
      uninstall) : > "$FLATPAK_LISTING" ;;
    esac
  }
  export -f flatpak
}

# An application installed in the user installation at a version.
#
# args:
#   $1  The application id
#   $2  The version
installed_fixture() {
  printf '%s\t%s\n' "$1" "$2" >> "$FLATPAK_LISTING"
}

@test "flatpak__exports_bin: the user installation's exports under XDG_DATA_HOME" {
  run flatpak__exports_bin
  assert_success
  assert_output "$BATS_TEST_TMPDIR/data/flatpak/exports/bin"
}

@test "flatpak__installed_version: reads the version from the user listing" {
  installed_fixture org.example.Other 9.9
  installed_fixture no.mifi.losslesscut 3.69.0

  run flatpak__installed_version no.mifi.losslesscut
  assert_success
  assert_output "3.69.0"
  assert grep -q "^list --user --app --columns=application,version$" "$FLATPAK_CALLS"
}

@test "flatpak__installed_version: prints nothing when the application is not installed" {
  run flatpak__installed_version no.mifi.losslesscut
  assert_success
  assert_output ""
}

@test "flatpak__installed: true at the pinned version, false at another, false when absent" {
  installed_fixture no.mifi.losslesscut 3.69.0

  run flatpak__installed no.mifi.losslesscut 3.69.0
  assert_output true
  run flatpak__installed no.mifi.losslesscut 3.70.0
  assert_output false
  run flatpak__installed org.example.Absent 1.0
  assert_output false
}

@test "flatpak__install: adds the remote, installs from it, and ends with the exports on PATH" {
  export FLATPAK_SERVES=3.69.0

  run flatpak__install no.mifi.losslesscut 3.69.0
  assert_success
  assert grep -q "^remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo$" "$FLATPAK_CALLS"
  assert grep -q "^install --user --noninteractive --assumeyes flathub no.mifi.losslesscut$" "$FLATPAK_CALLS"
  assert_output --partial "ready as $BATS_TEST_TMPDIR/data/flatpak/exports/bin/no.mifi.losslesscut"
}

@test "flatpak__install: a commit in the entry is the commit installed" {
  export FLATPAK_SERVES=3.69.0

  run flatpak__install no.mifi.losslesscut 3.69.0 1a2b3c
  assert_success
  assert grep -q -- "--commit=1a2b3c flathub no.mifi.losslesscut$" "$FLATPAK_CALLS"
}

@test "flatpak__install: fails naming the version Flathub served when it is not the pinned one" {
  export FLATPAK_SERVES=3.70.0

  run flatpak__install no.mifi.losslesscut 3.69.0
  assert_failure
  assert_output --partial "Flathub served version 3.70.0, and the declaration pins 3.69.0"
}

@test "flatpak__install: an application already at the pinned version is left alone" {
  installed_fixture no.mifi.losslesscut 3.69.0

  run flatpak__install no.mifi.losslesscut 3.69.0
  assert_success
  assert_output --partial "already installed"
  refute grep -q "^install " "$FLATPAK_CALLS"
}

@test "flatpak__uninstall: removes an installed application from the user installation" {
  installed_fixture no.mifi.losslesscut 3.69.0

  run flatpak__uninstall no.mifi.losslesscut
  assert_success
  assert grep -q "^uninstall --user --noninteractive --assumeyes no.mifi.losslesscut$" "$FLATPAK_CALLS"
}

@test "flatpak__uninstall: says so and runs nothing when the application is not installed" {
  run flatpak__uninstall no.mifi.losslesscut
  assert_success
  assert_output --partial "not installed, nothing to remove"
  refute grep -q "^uninstall " "$FLATPAK_CALLS"
}

@test "flatpak__assert_cli: fails with the channel to declare when flatpak is absent" {
  unset -f flatpak
  function command() { return 1; }
  export -f command

  run flatpak__assert_cli
  assert_failure
  assert_output --partial "declare it under the system channel"
}
