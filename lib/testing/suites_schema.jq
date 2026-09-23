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
# strategies come from one source (the adapter, via testing__runner_strategies).
#
# Runners are fed in sorted (jq `keys`) order so the composition is deterministic
# and the static mirror in schema/testmap.schema.json stays byte-stable.

include "jsonschema";

# The `discovery` property schema for one runner, built from its strategy enum.
def discovery_property($enum):
  { "type": "array",
    "items": { "type": "string", "enum": $enum },
    "description": "Test-discovery strategies to union. \"default\" expands to the runner's own suite_defaults.discovery; the rest are the strategies this runner supports (resolver-owned \"sibling\"/\"filename\", or runner-specific)."
  };

# The properties every suite carries whatever its runner: whether its tests
# stay inside their own process tree, and the areas a suite that does not
# declares it depends on. Composed onto each branch here, so a runner's
# fragment names only what its framework needs.
def reach_property:
  { "enum": ["in_tree", "out_of_tree"],
    "description": "Whether the suite's tests stay inside their own process tree. in_tree, the default: the trace map records what a test reads, and the trace selector may select by it. out_of_tree: the tests reach a service, a daemon or a container the trace cannot follow, so the trace selector never claims a file for the suite, and the suite runs whole on a change under any of its depends_on areas, or on every change that is not inert when it declares none."
  };

def depends_on_property:
  { "type": "array",
    "items": { "type": "string", "minLength": 1 },
    "description": "The dotted area names an out_of_tree suite depends on: a change under any of them, or under a nested area of one, selects the whole suite. A declared edge, for a dependency nothing can observe."
  };

def common_properties:
  .properties.reach = reach_property
  | .properties.depends_on = depends_on_property;

# One runner's branch: its fragment with the discovery and common properties.
def branch($runners; $id):
  $runners[$id] as $r
  | $r.schema
  | .properties.discovery = discovery_property($r.discovery)
  | common_properties;

# The suites block: one branch per registered runner, discriminated on runner.
def suites_schema:
  . as $runners
  | ($runners | keys | map(branch($runners; .))) as $branches
  | {
      "type": "object",
      "description": "Test suites for impacted-test dispatch, keyed by suite name. Each suite's shape is contributed by its framework runner; this block is composed from the registered runners' schema fragments (see lib/testing/adapter.sh testing__suites_schema). Do not hand-edit beyond mirroring that composition.",
      "additionalProperties": (
        jsonschema_discriminated_union("runner"; $branches)
        | .properties.runner.description = "Framework runner id that executes this suite. Must be one of the registered runners."
        | .description = "One test suite. `runner` selects the framework runner; the remaining fields are validated by that runner's contributed fragment."
      )
    };

suites_schema
