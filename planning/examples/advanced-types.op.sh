#!/usr/bin/env bash
# shellcheck disable=SC2155,SC2211,SC2288,SC2317,SC2329  # illustrative @-DSL example; not loaded by the prototype

# Example infra module: module types (infra.*), global primitives, and the cross-module cloud.datacenter type.

# --- Module types (infra.*) ---

@type.infra.endpoint() {
  @is() {
    local value="$1"
    local host="${value%%:*}"
    local port="${value##*:}"
    @url.is "$host"
    @port.is "$port"

    @out.url  host "$host"
    @out.port port "$port"

    @return.out
  }

  @default() {
    @out.url  host "localhost"
    @out.port port
    @return.out
  }
}

@type.infra.database-config() {
  @is() {
    local value="$1"
    local primary fallback
    primary=$(jq -r '.primary' <<< "$value")
    fallback=$(jq -r '.fallback // empty' <<< "$value")

    @infra.endpoint.is "$primary"
    if [[ -n "$fallback" ]]; then
      @infra.endpoint.is "$fallback"
    fi
    @return "$value"
  }

  @default() {
    @out.infra.endpoint primary "localhost:5432"
    @out.port[]         healthchecks 8080
    @return.out
  }
}

# --- Operation (infra.provision) ---

@operation.infra.provision() {
  @in.string                  name
  @in.cloud.datacenter        dc
  @in.infra.database-config?  db-override

  @out.string                 name
  @out.cloud.datacenter       dc
  @out.infra.database-config  db
  @out.infra.endpoint[]       replicas
  @out.string                 provisioned-at

  @remote
  @dangerous
  @note "Provisions a full infra stack in the target datacenter"

  @do() {
    local name=$(@in name)
    local dc=$(@in dc)
    local db_override=$(@in db-override)

    @out.string name "$name"
    @out.cloud.datacenter dc "$dc"

    if [[ -n "$db_override" ]]; then
      @out.infra.database-config db "$db_override"
    else
      @out.infra.database-config db "$({
        @out.infra.endpoint primary  "${dc}-db-primary.internal:5432"
        @out.infra.endpoint fallback "${dc}-db-replica.internal:5432"
        @out.port[]         healthchecks 8080 9090
        @return.out
      })"
    fi

    @out.object replicas "$({
      @out.infra.endpoint[] nodes \
        "${dc}-node-1.internal:6443" \
        "${dc}-node-2.internal:6443" \
        "${dc}-node-3.internal:6443"
      @return.out
    })"

    @out.time-iso provisioned-at

    @return.out
  }

  @undo() {
    local name=$(@in name)
    local dc=$(@in dc)
    @info "Tearing down $name in $dc"
  }

  @is-done() {
    local name=$(@in name)
    local dc=$(@in dc)
    curl -sf "https://${dc}-api.internal/status/${name}" > /dev/null
  }
}
