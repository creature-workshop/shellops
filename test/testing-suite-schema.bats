#!/usr/bin/env bats

# Composition + cross-runner validation for the runner-contributed suite schemas.
# Registers the real bats and cargo runners so the composed discriminated union
# is exercised end to end, and guards the static manifest mirror against drift.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"
}

# ==========================================================================
# jsonschema_discriminated_union (general primitive, no domain vocabulary)
# ==========================================================================

@test "discriminated_union: base enum + inlined oneOf from each branch's const" {
  local out
  out="$(jq -n -L "$SHELLOPS_DIR/lib/structs/jq" 'include "jsonschema";
    jsonschema_discriminated_union("kind"; [
      {"properties":{"kind":{"const":"a"}},"additionalProperties":false},
      {"properties":{"kind":{"const":"b"}},"additionalProperties":false}
    ])')"

  assert_equal "$(jq -c '.required' <<< "$out")" '["kind"]'
  assert_equal "$(jq -c '.properties.kind.enum' <<< "$out")" '["a","b"]'
  assert_equal "$(jq -c '.oneOf | length' <<< "$out")" "2"
  # The primitive is general: it adds no description or domain vocabulary, and the
  # discriminator is whatever the caller named (here "kind", not "runner").
  assert_equal "$(jq -r 'has("description")' <<< "$out")" "false"
}

# ==========================================================================
# testing_suites_schema (composition)
# ==========================================================================

@test "suites_schema: composes a discriminated union over the registered runners" {
  local schema
  schema="$(testing_suites_schema)"

  # Base layer: an object map whose values carry a runner drawn from a known enum.
  assert_equal "$(@get "$schema" '.type')" "object"
  assert_equal "$(printf '%s' "$schema" | jq -c '.additionalProperties.properties.runner.enum')" '["bats","cargo"]'

  # One oneOf branch per registered runner.
  assert_equal "$(@len "$(@get "$schema" '.additionalProperties.oneOf')")" "2"
}

@test "suites_schema: each branch is inlined (no \$ref), so the validator enforces it" {
  local schema refs
  schema="$(testing_suites_schema)"
  refs="$(printf '%s' "$schema" | jq '[ .. | objects | select(has("$ref")) ] | length')"
  assert_equal "$refs" "0"
}

@test "suites_schema: every runner's discovery enum carries the universal default plus its opted-in strategies" {
  local schema alldefault bats_enum cargo_enum
  schema="$(testing_suites_schema)"

  # "default" is the only UNIVERSAL strategy -- every branch's discovery enum
  # carries it, and runners never re-enumerate it in their fragments.
  alldefault="$(printf '%s' "$schema" | jq -c '
    [ .additionalProperties.oneOf[]
      | .properties.discovery.items.enum
      | index("default") != null ]
    | all')"
  assert_equal "$alldefault" "true"

  # Beyond default, each runner's enum carries exactly the strategies it opts into
  # (composer = ["default"] + <runner>_strategies): bats the resolver-owned
  # sibling/filename, cargo its package-based crate -- and not each other's.
  bats_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[]
    | select(.properties.runner.const == "bats") | .properties.discovery.items.enum')"
  cargo_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[]
    | select(.properties.runner.const == "cargo") | .properties.discovery.items.enum')"
  assert_equal "$bats_enum" '["default","sibling","filename"]'
  assert_equal "$cargo_enum" '["default","crate"]'
}

# ==========================================================================
# testing_validate_suites (per-runner enforcement)
# ==========================================================================

@test "validate_suites: accepts a valid bats suite and a valid cargo suite" {
  run testing_validate_suites '{"unit":{"runner":"bats","root":"test","glob":"*.bats"},"crate":{"runner":"cargo"}}'
  assert_success
}

@test "validate_suites: a bare runner-only suite validates for each runner" {
  run testing_validate_suites '{"unit":{"runner":"bats"},"crate":{"runner":"cargo"}}'
  assert_success
}

@test "validate_suites: an empty suites object is valid" {
  run testing_validate_suites '{}'
  assert_success
}

@test "validate_suites: a bats-only field on a cargo suite is rejected" {
  run testing_validate_suites '{"crate":{"runner":"cargo","glob":"*.rs"}}'
  assert_failure
}

@test "validate_suites: a cargo suite carrying bats's root is rejected" {
  run testing_validate_suites '{"crate":{"runner":"cargo","root":"test"}}'
  assert_failure
}

@test "validate_suites: an unknown field on a bats suite is rejected" {
  run testing_validate_suites '{"unit":{"runner":"bats","bogus":1}}'
  assert_failure
}

@test "validate_suites: an unknown runner is rejected" {
  run testing_validate_suites '{"unit":{"runner":"pytest"}}'
  assert_failure
}

@test "validate_suites: a suite missing the runner field is rejected" {
  run testing_validate_suites '{"unit":{"root":"test"}}'
  assert_failure
}

# ==========================================================================
# discovery strategies + multi-glob/exclude (per-runner enumeration)
# ==========================================================================

@test "validate_suites: bats accepts an array glob and an exclude" {
  run testing_validate_suites '{"unit":{"runner":"bats","glob":["*.bats","*.bash"],"exclude":"*_gen.bats"}}'
  assert_success
}

@test "validate_suites: bats accepts default plus its opted-in sibling/filename strategies" {
  run testing_validate_suites '{"unit":{"runner":"bats","discovery":["sibling","filename","default"]}}'
  assert_success
}

@test "validate_suites: cargo accepts default plus its package-based crate strategy" {
  run testing_validate_suites '{"pkg":{"runner":"cargo","discovery":["crate","default"]}}'
  assert_success
}

@test "validate_suites: a cargo suite naming bats's sibling/filename strategies is rejected" {
  run testing_validate_suites '{"pkg":{"runner":"cargo","discovery":["sibling","filename"]}}'
  assert_failure
}

@test "validate_suites: a bats suite naming cargo's idiosyncratic crate strategy is rejected" {
  run testing_validate_suites '{"unit":{"runner":"bats","discovery":["crate"]}}'
  assert_failure
}

@test "validate_suites: an unknown discovery strategy is rejected" {
  run testing_validate_suites '{"unit":{"runner":"bats","discovery":["sorcery"]}}'
  assert_failure
}

@test "validate_suites: cargo still rejects bats's file-layout fields" {
  run testing_validate_suites '{"pkg":{"runner":"cargo","glob":"*.rs"}}'
  assert_failure
}

# ==========================================================================
# static-schema drift guard
# ==========================================================================

@test "drift: the static manifest suites block mirrors the runtime composition" {
  local runtime static
  runtime="$(testing_suites_schema | jq -S .)"
  static="$(jq -S '.properties.testing.properties.suites' \
    "$SHELLOPS_DIR/schema/manifest.optional.schema.json")"

  assert_equal "$runtime" "$static"
}
