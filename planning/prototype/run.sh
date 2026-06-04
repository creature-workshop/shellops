#!/usr/bin/env bash
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/runtime.sh"

# --- Discover and load ops by path (FQN derived from the filesystem path) ---
#
# load_ops_tree globs *.op.sh, registers types before ops, and derives every
# op's FQN from its path. The cloud/ demo proves a module-scoped type:
# ops/cloud/types.op.sh @type.datacenter -> cloud.datacenter. Primitives
# (string/int/.../semver/port) are global, registered in runtime.sh.
LIB_DIR="$(cd "$DIR/../.." && pwd)/lib"
OPS_DIR="$DIR/ops"

echo "=== Loading std-lib ops from lib/ (path-derived FQNs) ==="
load_ops_tree "$LIB_DIR"

echo ""
echo "=== Loading prototype demo ops from ops/ (path-derived FQNs) ==="
load_ops_tree "$OPS_DIR"

# --- Registry dump ---
echo ""
dump_registry

# --- Dispatch tests ---
echo ""
echo "=== Dispatch: git.sign ==="
result=$(dispatch "git.sign" "do" "my-gpg-key")
echo "  $result"

echo ""
echo "=== Dispatch: git.sign @undo ==="
result=$(dispatch "git.sign" "undo")
echo "  $result"

echo ""
echo "=== Dispatch: git.current-branch (real lib op, path-derived FQN) ==="
result=$(dispatch "git.current-branch" "do")
echo "  $result"

echo ""
echo "=== Dispatch: log.info (real lib op; writes INFO: to stderr, void return) ==="
result=$(dispatch "log.info" "do" "hello from log.info")
echo "  stdout(empty for void op)='$result'"

echo ""
echo "=== Dispatch: deploy ==="
result=$(dispatch "deploy" "do" "api-server" "v2.1.0" "8443")
echo "  $result"

echo ""
echo "=== Dispatch: condition.eq (match) ==="
result=$(dispatch "condition.eq" "do" "hello" "hello")
echo "  $result"

echo ""
echo "=== Dispatch: condition.eq (no match) ==="
result=$(dispatch "condition.eq" "do" "hello" "world")
echo "  $result"

echo ""
echo "=== Dispatch: release ==="
result=$(dispatch "release" "do" "1.4.2" "production")
echo "  $result"

# --- Type constructor tests ---
echo ""
echo "=== Primitives: bare name (global, never imported) ==="
echo "  @port (default):        $(@port)"
echo "  @port 8080:             $(@port 8080)"
echo "  @semver 1.2.3:          $(@semver "1.2.3")"
echo "  @secret (default):      $(@secret)"
echo "  @secret hunter2:        $(@secret "hunter2")"

echo ""
echo "=== Module type: referenced by dotted FQN ==="
echo "  @cloud.datacenter (default):    $(@cloud.datacenter)"
echo "  @cloud.datacenter production:   $(@cloud.datacenter "production")"

echo ""
echo "=== Type validation: rejections ==="
@port 99999 2>/dev/null       && echo "  FAIL: port 99999"       || echo "  PASS: port 99999 rejected"
@semver "not.a.ver" 2>/dev/null && echo "  FAIL: semver not.a.ver" || echo "  PASS: semver not.a.ver rejected"
@cloud.datacenter "mars" 2>/dev/null  && echo "  FAIL: dc mars"     || echo "  PASS: cloud.datacenter mars rejected"

# --- Collision check ---
echo ""
echo "=== No leaked inner functions ==="
ok=true
for fn in @do @undo @is-done @is; do
    declare -F "$fn" &>/dev/null && { echo "  LEAK: $fn"; ok=false; }
done
$ok && echo "  PASS"
