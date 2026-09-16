#!/bin/sh

: <<'DOC'
Runs one manager's own commands over one package: whether that manager carries
the package, whether it offers a given version, and the install itself. A
manager that cannot answer at all -- a wedged index, a lock it never got --
fails rather than answering "no such package", so an infrastructure fault is
never reported as a missing package. An
install pins the version where the manager can pin one; where it cannot, or
where the pinned version is not on offer, it warns and takes the latest, so a
pin never costs the caller the install.

The package indexes are refreshed once per shell, ahead of the first install.
Anything that leaves them stale clears __system_packages__indexes_refreshed,
which puts the next install back in front of a refresh.
DOC

__system_packages__indexes_refreshed=false

__system_packages__refresh_indexes() {
  if [ "$__system_packages__indexes_refreshed" = true ]; then
    return 0
  fi

  for __system_packages__refresh_indexes__manager in $__system_packages__available; do
    __system_packages__refresh_indexes__update_cmd=$(__system_packages__cfg "$__system_packages__refresh_indexes__manager" "update")
    if [ -n "$__system_packages__refresh_indexes__update_cmd" ]; then
      $__system_packages__refresh_indexes__update_cmd >/dev/null 2>&1 || true
    fi
  done

  __system_packages__indexes_refreshed=true
}

__system_packages__package_exists() {
  __system_packages__package_exists__cmd=$(__system_packages__cfg "$1" "exists")
  if [ -z "$__system_packages__package_exists__cmd" ]; then
    error "Manager $1 does not support package existence checks"
    return 1
  fi

  __system_packages__package_exists__stderr="$($__system_packages__package_exists__cmd "$2" 2>&1 >/dev/null)"
  __system_packages__package_exists__status=$?

  if [ "$__system_packages__package_exists__status" -eq 0 ]; then
    @true
    return 0
  fi

  if __system_packages__says_missing "$1" "$__system_packages__package_exists__status"; then
    @false
    return 0
  fi

  error "$1 could not answer whether $2 exists (status $__system_packages__package_exists__status): $__system_packages__package_exists__stderr"
  return 1
}

: <<'DOC'
Succeeds when the status is the one this manager exits with to say it carries
no such package, printing nothing either way.

A manager that declares no missing_status has no way to tell a clean negative
from a failure, so every non-zero status reads as "no such package" -- the
behaviour every manager had before apt declared one.

  __system_packages__says_missing apt 100  ->  succeeds
DOC
__system_packages__says_missing() {
  __system_packages__says_missing__declared=$(__system_packages__cfg "$1" "missing_status")

  if ! @defined "$__system_packages__says_missing__declared"; then
    return 0
  fi

  [ "$2" = "$__system_packages__says_missing__declared" ]
}

__system_packages__run_install() {
  __system_packages__run_install__manager="$1"
  __system_packages__run_install__package="$2"
  __system_packages__run_install__version="${3:-}"

  __system_packages__run_install__install_cmd=$(__system_packages__cfg "$__system_packages__run_install__manager" "install")
  __system_packages__run_install__version_fmt=$(__system_packages__cfg "$__system_packages__run_install__manager" "version_format")

  if [ -n "$__system_packages__run_install__version" ] && [ -z "$__system_packages__run_install__version_fmt" ]; then
    warn "$__system_packages__run_install__manager does not support version pinning; installing latest $__system_packages__run_install__package"
    $__system_packages__run_install__install_cmd "$__system_packages__run_install__package"
    return
  fi

  if [ -z "$__system_packages__run_install__version" ] || [ -z "$__system_packages__run_install__version_fmt" ]; then
    $__system_packages__run_install__install_cmd "$__system_packages__run_install__package"
    return
  fi

  if ! __system_packages__version_available "$__system_packages__run_install__manager" "$__system_packages__run_install__package" "$__system_packages__run_install__version"; then
    warn "version $__system_packages__run_install__version not available for $__system_packages__run_install__package via $__system_packages__run_install__manager; installing latest"
    $__system_packages__run_install__install_cmd "$__system_packages__run_install__package"
    return
  fi

  __system_packages__run_install__spec="$(string_replace "$__system_packages__run_install__version_fmt" "{package}" "$__system_packages__run_install__package")"
  __system_packages__run_install__spec="$(string_replace "$__system_packages__run_install__spec" "{version}" "$__system_packages__run_install__version")"
  $__system_packages__run_install__install_cmd "$__system_packages__run_install__spec"
}

__system_packages__version_available() {
  __system_packages__version_available__check_cmd=$(__system_packages__cfg "$1" "version_check")
  if [ -z "$__system_packages__version_available__check_cmd" ]; then
    return 1
  fi

  $__system_packages__version_available__check_cmd "$2" 2>/dev/null | grep -q "$3"
}
