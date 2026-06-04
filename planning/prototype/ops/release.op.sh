#!/usr/bin/env bash
# shellcheck disable=SC2211,SC2288,SC2317  # @-DSL array syntax + indirect dispatch

# Demo: bare-name primitive (semver) + dotted module type (cloud.datacenter).
@operation.release() {
  @in.semver version
  @in.cloud.datacenter dc

  @out.semver version
  @out.cloud.datacenter dc
  @out.string[] targets

  @do() {
    local version
    local dc

    version=$(@in version)
    dc=$(@in dc)

    @out.semver version "$version"
    @out.cloud.datacenter dc "$dc"
    @out.string[] targets "${dc}-primary" "${dc}-replica"

    @return.out
  }

  @is-done() {
    return 1
  }
}
