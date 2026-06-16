# suites_schema.jq -- assemble the registered runners' suite-config fragments
# into the manifest `testing.suites` schema.
#
# This is the TIA-specific glue around the general primitive
# `jsonschema_discriminated_union` (in the jsonschema module): it keys the union
# on the `runner` field, feeds it each runner's contributed fragment, and wraps
# the result as the `suites` object's `additionalProperties` (each suite is one
# union value). The general union-building logic lives in the jsonschema module
# so it can be reused; only the `runner`-keying, the per-runner discovery enum,
# and the surrounding descriptions are testing-specific and stay here.
#
# Input: an object mapping each registered runner id to {schema, discovery},
# where `schema` is the runner's suite-config fragment and `discovery` is the
# full ordered list of strategy names valid for that runner -- "default" plus
# whatever the runner opted into (its <id>_strategies). Fragments no longer
# declare a `discovery` property themselves; the composer generates it from this
# list, so the universal "default" is enumerated once and each runner's opted-in
# strategies come from one source (the adapter, via testing_runner_strategies).
#
# Runners are fed in sorted (jq `keys`) order so the composition is deterministic
# and the static mirror in schema/manifest.optional.schema.json stays byte-stable.

include "jsonschema";

# The `discovery` property schema for one runner, built from its strategy enum.
def discovery_property($enum):
  { "type": "array",
    "items": { "type": "string", "enum": $enum },
    "description": "Test-discovery strategies to union. \"default\" expands to the runner's own suite_defaults.discovery; the rest are the strategies this runner supports (resolver-owned \"sibling\"/\"filename\", or runner-specific)."
  };

. as $runners
| ($runners | keys) as $ids
| ($ids | map(
    $runners[.] as $r
    | $r.schema
    | .properties.discovery = discovery_property($r.discovery)
  )) as $branches
| {
    "type": "object",
    "description": "Test suites for impacted-test dispatch, keyed by suite name. Each suite's shape is contributed by its framework runner; this block is composed from the registered runners' schema fragments (see lib/testing/adapter.sh testing_suites_schema). Do not hand-edit beyond mirroring that composition.",
    "additionalProperties": (
      jsonschema_discriminated_union("runner"; $branches)
      | .properties.runner.description = "Framework runner id that executes this suite. Must be one of the registered runners."
      | .description = "One test suite. `runner` selects the framework runner; the remaining fields are validated by that runner's contributed fragment."
    )
  }
