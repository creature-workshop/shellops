#!/usr/bin/env bash
# shellcheck disable=SC2317  # inner contract bodies run only via indirect dispatch
set -uo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
source "$DIR/runtime.sh"

# ============================================================
# Inline concept tests for the canonical @in / @out API
# ============================================================

# Inline ops are authored module-relative (inner name = local op only); the FQN
# is supplied explicitly to load_op, mirroring what path discovery computes.
@operation.sign() {
    @in.string key
    @out.string signature
    @note "Requires GPG key on the local machine"

    @do() {
        local key

        key=$(@in key)
        @out.string signature "signed-by-$key"
        @return.out
    }

    @undo() {
        @return "$(@string "undone:git.sign")"
    }

    @is-done() {
        return 1
    }
}

# Consumes a bare primitive (semver) + a dotted module type (cloud.datacenter).
@operation.provision() {
    @in.semver version
    @in.cloud.datacenter dc
    @out.cloud.datacenter dc

    @do() {
        local dc

        dc=$(@in dc)
        @out.cloud.datacenter dc "$dc"
        @return.out
    }
}

@type.datacenter() {
    @is() {
        local val="$1"

        case "$val" in
            alpha|beta|production) @return "\"$val\"" ;;
            *) @throw "'$val' is not a valid datacenter"; return 1 ;;
        esac
    }

    @default() {
        @return "\"alpha\""
    }
}

echo "=== Loading ==="
# Module type: registered under its module-scoped FQN, not the bare local name.
load_type "@type.datacenter" "cloud.datacenter"; echo "  type:cloud.datacenter"
load_op "git.sign"      "@operation.sign";      echo "  git.sign"
load_op "cloud.provision" "@operation.provision"; echo "  cloud.provision"

echo ""
echo "=== Registry ==="
for k in "${!__reg_inputs[@]}"; do echo "  $k inputs: ${__reg_inputs[$k]}"; done
for k in "${!__reg_outputs[@]}"; do echo "  $k outputs: ${__reg_outputs[$k]}"; done
for k in "${!__reg_contracts[@]}"; do echo "  $k contracts: [${__reg_contracts[$k]}]"; done

echo ""
echo "=== Dispatch map ==="
for k in $(printf '%s\n' "${!__dispatch[@]}" | sort); do
    echo "  $k -> ${__dispatch[$k]}"
done

echo ""
echo "=== Collision: @do should not exist raw ==="
declare -F @do &>/dev/null && echo "  FAIL: @do leaked" || echo "  PASS: @do cleaned up"

echo ""
echo "=== Dispatch calls ==="
echo "  git.sign @do:        $(dispatch "git.sign" "do" "my-gpg-key")"
echo "  git.sign @undo:      $(dispatch "git.sign" "undo")"
echo "  cloud.provision @do: $(dispatch "cloud.provision" "do" "1.2.3" "production")"

echo ""
echo "=== Primitives: bare name (global) ==="
echo "  @semver 1.2.3: $(@semver "1.2.3")"
echo "  @port 8080:    $(@port 8080)"
@semver "1.2.3" >/dev/null 2>&1 && echo "  PASS: @semver valid" || echo "  FAIL: @semver valid"
@semver "nope" 2>/dev/null && echo "  FAIL: @semver rejects" || echo "  PASS: @semver rejects bad input"

echo ""
echo "=== Module type: referenced by dotted FQN ==="
echo "  @cloud.datacenter default: $(@cloud.datacenter)"
echo "  @cloud.datacenter beta:    $(@cloud.datacenter "beta")"
@cloud.datacenter.is "production" && echo "  PASS: cloud.datacenter production" || echo "  FAIL"
@cloud.datacenter.is "mars" 2>/dev/null && echo "  FAIL: cloud.datacenter mars" || echo "  PASS: cloud.datacenter mars rejected"

echo ""
echo "=== No leaked inner functions ==="
ok=true
for fn in @do @undo @is-done @is @default; do
    declare -F "$fn" &>/dev/null && { echo "  LEAK: $fn"; ok=false; }
done
$ok && echo "  PASS"
