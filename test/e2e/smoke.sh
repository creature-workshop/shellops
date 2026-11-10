#!/usr/bin/env bash
# shellops install/init smoke test.
#
# Builds a throwaway consumer project that pulls shellops in as a submodule,
# runs init, and asserts the resulting files, dispatcher behavior, and
# idempotency. Run in CI, but also runnable locally:
#
#   test/e2e/smoke.sh /path/to/shellops/checkout
set -euo pipefail

# Script-scoped so the EXIT trap can clean it up after main() returns.
workdir=""

# Build a fresh consumer project that pulls the shellops checkout in as a
# submodule under shell/.ops, then commit it. shell-logs' relative URL
# resolves beside wherever shellops was cloned from, which for a local
# checkout is nothing, so it comes from the checkout's own shell/.logs.
build_consumer_project() {
  local shellops_checkout="$1"
  git init -q
  git config user.name "smoke-test"
  git config user.email "smoke@test"
  git config --global protocol.file.allow always
  git submodule add -q "file://$shellops_checkout" shell/.ops
  git -C shell/.ops config submodule.shell/.logs.url "file://$shellops_checkout/shell/.logs"
  git add -A && git commit -q -m "add shellops submodule"
}

# The consumer's shellops is cloned from a local path, so none of the trees
# the lock pins sits beside its origin. Names each one beside the checkout's
# own origin, which is where a consumer on the forge finds them.
name_siblings() {
  local origin name
  origin="$(git -C "$1" remote get-url origin)"
  for name in $(sibling_names "$1"); do
    export "$(sibling_variable "$name")=${origin%/*}/$name.git"
  done
}

# The names of the git trees the checkout's lock pins, one per line, read the
# way the boot reads them.
sibling_names() {
  awk -f "$1/lib/self/lock/lines.awk" -f "$1/lib/self/pins.awk" "$1/.ops/lock" | cut -d '|' -f 1 | sort -u
}

# The variable that names a tree's repository: SHELL_LOGS_URL for shell-logs.
sibling_variable() {
  printf '%s_URL\n' "$1" | tr 'a-z-' 'A-Z_'
}

# Run init, skipping tool installation -- CI validates the dispatcher only.
run_init() {
  shell/.ops/init --no-install
}

# The init run should leave the dispatcher, .envrc, and .gitignore in place.
verify_artifacts() {
  test -x shell/ops
  test -f .envrc
  test -f .gitignore
  # shellcheck disable=SC2016  # matching the literal "$PROJ" text in .envrc
  grep -qF 'source "$PROJ/shell/.ops/.envrc"' .envrc
  grep -qxF 'shell/ops' .gitignore
  test -x .ops/boot
  if grep -q '^SHELLOPS_[A-Z]*_SEED=' .ops/boot; then
    echo "the boot carries a seed; the lock holds them now" >&2
    exit 1
  fi
  grep -q '^    "doc": [0-9]' .ops/lock
  grep -q '^    "line": [0-9]' .ops/lock
}

# The boot init wrote fetches the submodule and runs init again.
verify_boot() {
  ./.ops/boot --no-install
}

# The dispatcher should list commands and surface per-command help.
verify_dispatcher() {
  PROJ="$(pwd)"
  export PROJ
  source .envrc
  output="$(shell/ops 2>&1 || true)" && echo "$output" | grep -q "Commands:"
  output="$(shell/ops git-bump --help 2>&1 || true)" && echo "$output" | grep -q "Usage:"
}

# Re-running init must not duplicate the .envrc/.gitignore lines it manages,
# and must keep the seeds the lock carries.
verify_idempotency() {
  local seed_before
  seed_before="$(grep '^    "\(doc\|line\)": [0-9]' .ops/lock)"
  shell/.ops/init
  test "$(grep '^    "\(doc\|line\)": [0-9]' .ops/lock)" = "$seed_before"
  # shellcheck disable=SC2016  # matching the literal "$PROJ" text in .envrc
  test "$(grep -c 'source "$PROJ/shell/.ops/.envrc"' .envrc)" -eq 1
  test "$(grep -cx 'shell/ops' .gitignore)" -eq 1
}

main() {
  local shellops_checkout="${1:-${CI_PROJECT_DIR:?set CI_PROJECT_DIR or pass the shellops checkout path}}"
  workdir="$(mktemp -d)"
  trap 'rm -rf "$workdir"' EXIT
  cd "$workdir"

  build_consumer_project "$shellops_checkout"
  name_siblings "$shellops_checkout"
  run_init
  verify_artifacts
  verify_dispatcher
  verify_boot
  verify_idempotency

  echo "smoke test passed"
}

main "$@"
