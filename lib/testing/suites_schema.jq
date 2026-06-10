# suites_schema.jq -- assemble the registered runners' suite-config fragments
# into the manifest `areas.suites` schema.
#
# This is the TIA-specific glue around the general primitive
# `jsonschema_discriminated_union` (in the jsonschema module): it keys the union
# on the `runner` field, feeds it each runner's contributed fragment, and wraps
# the result as the `suites` object's `additionalProperties` (each suite is one
# union value). The general union-building logic lives in the jsonschema module
# so it can be reused; only the `runner`-keying, the universal discovery set, and
# the surrounding descriptions are testing-specific and stay here.
#
# Input: an object mapping each registered runner id to its suite-config schema
# fragment, e.g. {"bats": {<bats fragment>}, "cargo": {<cargo fragment>}}.
#
# Runners are fed in sorted (jq `keys`) order so the composition is deterministic
# and the static mirror in schema/manifest.optional.schema.json stays byte-stable.

include "jsonschema";

# The discovery strategies the resolver implements for EVERY runner: "colocate"
# and "stem" (universal file/stem matching) plus "default" (expand to the
# runner's own suite_defaults.discovery). A runner fragment enumerates only its
# OWN idiosyncratic strategies (e.g. cargo's package-based "crate"); this glue
# unions the universal set into every runner's `discovery` enum so the universal
# strategies are implemented once and never re-enumerated per runner.
def universal_discovery: ["colocate", "stem", "default"];

# Augment one branch's `discovery` enum with the universal strategies. A runner
# that names idiosyncratic strategies (cargo: "crate") keeps its fragment's
# property and description, with the universal set prepended to its enum; a runner
# with none (bats) gets a universal-only `discovery` property added here.
def inject_universal_discovery:
  if (.properties | has("discovery"))
  then .properties.discovery.items.enum =
         (universal_discovery + .properties.discovery.items.enum)
  else .properties.discovery = {
         "type": "array",
         "items": { "type": "string", "enum": universal_discovery },
         "description": "Test-discovery strategies to union: \"colocate\" (tests under the area's own paths), \"stem\" (tests under the runner's root whose stem matches an area source file), and \"default\" (expands to the runner's own default discovery)."
       }
  end;

. as $fragments
| ($fragments | keys) as $ids
| ($ids | map($fragments[.] | inject_universal_discovery)) as $branches
| {
    "type": "object",
    "description": "Test suites for impacted-test dispatch, keyed by suite name. Each suite's shape is contributed by its framework runner; this block is composed from the registered runners' schema fragments (see lib/testing/adapter.sh testing_suites_schema). Do not hand-edit beyond mirroring that composition.",
    "additionalProperties": (
      jsonschema_discriminated_union("runner"; $branches)
      | .properties.runner.description = "Framework runner id that executes this suite. Must be one of the registered runners."
      | .description = "One test suite. `runner` selects the framework runner; the remaining fields are validated by that runner's contributed fragment."
    )
  }
