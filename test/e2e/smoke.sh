#!/usr/bin/env bash
# shellops install/init smoke test.
#
# Builds a throwaway consumer project that pulls shellops in as a submodule,
# runs init, and asserts the resulting files, dispatcher behavior, and
# idempotency. Driven by .gitlab-ci/_smoke-test.yml, but runnable locally:
#
#   test/e2e/smoke.sh /path/to/shellops/checkout
set -euo pipefail

shellops_checkout="${1:-${CI_PROJECT_DIR:?set CI_PROJECT_DIR or pass the shellops checkout path}}"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

# 1) Construct a fresh consumer project that pulls shellops in as a submodule.
cd "$workdir"
git init -q
git config user.name "smoke-test"
git config user.email "smoke@test"
git config --global protocol.file.allow always
git submodule add -q "file://$shellops_checkout" shell/.ops
git add -A && git commit -q -m "add shellops submodule"

# 2) Run init (skip tool installation -- CI validates the dispatcher only).
shell/.ops/init --no-install

# 3) Verify artifacts.
test -x shell/ops
test -f .envrc
test -f .gitignore
# shellcheck disable=SC2016  # matching the literal "$PROJ" text written into .envrc
grep -qF 'source "$PROJ/shell/.ops/.envrc"' .envrc
grep -qxF 'shell/ops' .gitignore

# 4) Verify the dispatcher prints commands + per-command help.
PROJ="$(pwd)"
export PROJ
source .envrc
output="$(shell/ops 2>&1 || true)" && echo "$output" | grep -q "Commands:"
output="$(shell/ops git-bump --help 2>&1 || true)" && echo "$output" | grep -q "Usage:"

# 5) Verify idempotency: re-init does not duplicate .envrc/.gitignore lines.
shell/.ops/init
# shellcheck disable=SC2016  # matching the literal "$PROJ" text written into .envrc
test "$(grep -c 'source "$PROJ/shell/.ops/.envrc"' .envrc)" -eq 1
test "$(grep -cx 'shell/ops' .gitignore)" -eq 1

echo "smoke test passed"
