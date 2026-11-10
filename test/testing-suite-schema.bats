#!/usr/bin/env bats

# Composition + cross-runner validation for the runner-contributed suite schemas.
# Loads every real runner through frameworks.sh so the composed discriminated
# union is exercised end to end, and guards the static manifest mirror against
# drift: a runner the scan finds is a runner the mirror has to know.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks.sh"
}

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

@test "suites_schema: composes a discriminated union over the registered runners" {
  local schema
  schema="$(testing__suites_schema)"

  # Base layer: an object map whose values carry a runner drawn from a known enum.
  @get at1 "$schema" '.type'
  assert_equal "$at1" "object"
  assert_equal "$(printf '%s' "$schema" | jq -c '.additionalProperties.properties.runner.enum')" '["bats","cargo","llvm_cov","nextest","node_test","playwright","pytest","rust_doctest","tarpaulin","unittest","vitest"]'

  # One oneOf branch per registered runner.
  @get at2 "$schema" '.additionalProperties.oneOf'
  @len at3 "$at2"
  assert_equal "$at3" "11"
}

@test "suites_schema: each branch is inlined (no \$ref), so the validator enforces it" {
  local schema refs
  schema="$(testing__suites_schema)"
  refs="$(printf '%s' "$schema" | jq '[ .. | objects | select(has("$ref")) ] | length')"
  assert_equal "$refs" "0"
}

@test "suites_schema: every runner's discovery enum carries the universal default plus its opted-in strategies" {
  local schema alldefault bats_enum cargo_enum vitest_enum
  schema="$(testing__suites_schema)"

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
  # sibling/filename, cargo its package-walk native, vitest its own native -- and
  # not each other's.
  bats_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[]
    | select(.properties.runner.const == "bats") | .properties.discovery.items.enum')"
  cargo_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[]
    | select(.properties.runner.const == "cargo") | .properties.discovery.items.enum')"
  vitest_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[]
    | select(.properties.runner.const == "vitest") | .properties.discovery.items.enum')"
  assert_equal "$(json_of "$bats_enum")" '["default","sibling","filename"]'
  assert_equal "$(json_of "$cargo_enum")" '["default","native"]'
  assert_equal "$(json_of "$vitest_enum")" '["default","native"]'
}

@test "validate_suites: accepts a valid bats suite and a valid cargo suite" {
  run testing__validate_suites '{"unit":{"runner":"bats","root":"test","glob":"*.bats"},"crate":{"runner":"cargo"}}'
  assert_success
}

@test "validate_suites: a bare runner-only suite validates for each runner" {
  run testing__validate_suites '{"unit":{"runner":"bats"},"crate":{"runner":"cargo"}}'
  assert_success
}

@test "validate_suites: an empty suites object is valid" {
  run testing__validate_suites '{}'
  assert_success
}

@test "validate_suites: a bats-only field on a cargo suite is rejected" {
  run testing__validate_suites '{"crate":{"runner":"cargo","glob":"*.rs"}}'
  assert_failure
}

@test "validate_suites: a cargo suite carrying bats's root is rejected" {
  run testing__validate_suites '{"crate":{"runner":"cargo","root":"test"}}'
  assert_failure
}

@test "validate_suites: an unknown field on a bats suite is rejected" {
  run testing__validate_suites '{"unit":{"runner":"bats","bogus":1}}'
  assert_failure
}

@test "validate_suites: an unknown runner is rejected" {
  run testing__validate_suites '{"unit":{"runner":"mocha"}}'
  assert_failure
}

@test "validate_suites: a suite missing the runner field is rejected" {
  run testing__validate_suites '{"unit":{"root":"test"}}'
  assert_failure
}

@test "validate_suites: every runner's suite accepts reach and depends_on, and a reach outside the set is rejected" {
  run testing__validate_suites '{"e2e":{"runner":"bats","reach":"out_of_tree","depends_on":["services.api","schema"]},"crate":{"runner":"cargo","reach":"in_tree"},"cov":{"runner":"llvm_cov","depends_on":[]}}'
  assert_success

  run testing__validate_suites '{"e2e":{"runner":"bats","reach":"sideways"}}'
  assert_failure

  run testing__validate_suites '{"e2e":{"runner":"bats","depends_on":"services.api"}}'
  assert_failure
}

@test "validate_suites: bats accepts an array glob and an exclude" {
  run testing__validate_suites '{"unit":{"runner":"bats","glob":["*.bats","*.bash"],"exclude":"*_gen.bats"}}'
  assert_success
}

@test "validate_suites: bats accepts default plus its opted-in sibling/filename strategies" {
  run testing__validate_suites '{"unit":{"runner":"bats","discovery":["sibling","filename","default"]}}'
  assert_success
}

@test "validate_suites: cargo accepts default plus its package-walk native strategy" {
  run testing__validate_suites '{"pkg":{"runner":"cargo","discovery":["native","default"]}}'
  assert_success
}

@test "validate_suites: a cargo suite naming bats's sibling/filename strategies is rejected" {
  run testing__validate_suites '{"pkg":{"runner":"cargo","discovery":["sibling","filename"]}}'
  assert_failure
}

@test "validate_suites: a bats suite naming the native strategy it lacks is rejected" {
  run testing__validate_suites '{"unit":{"runner":"bats","discovery":["native"]}}'
  assert_failure
}

@test "validate_suites: an unknown discovery strategy is rejected" {
  run testing__validate_suites '{"unit":{"runner":"bats","discovery":["sorcery"]}}'
  assert_failure
}

@test "validate_suites: cargo still rejects bats's file-layout fields" {
  run testing__validate_suites '{"pkg":{"runner":"cargo","glob":"*.rs"}}'
  assert_failure
}

@test "drift: the static testmap suites block mirrors the runtime composition" {
  local runtime static
  runtime="$(testing__suites_schema | jq -S .)"
  static="$(jq -S '.properties.suites' \
    "$SHELLOPS_DIR/schema/testmap.schema.json")"

  assert_equal "$runtime" "$static"
}

@test "validate_suites: fully specified coverage suites validate" {
  run testing__validate_suites '{"cov":{"runner":"tarpaulin","manifest":"engine/Cargo.toml","ignore":["src/bin/*"],"report_dir":"reports/cov","cargo_args":["--locked"]},"regions":{"runner":"llvm_cov","manifest":"engine/Cargo.toml","ignore":"src/bin/","report_dir":"reports/regions","cargo_args":[],"harness":"nextest"}}'
  assert_success
}

@test "validate_suites: an llvm_cov harness is cargo or nextest, and tarpaulin has none" {
  run testing__validate_suites '{"regions":{"runner":"llvm_cov","harness":"tarpaulin"}}'
  assert_failure

  run testing__validate_suites '{"cov":{"runner":"tarpaulin","harness":"nextest"}}'
  assert_failure
}

@test "validate_suites: ignore accepts a string or a list on both coverage runners" {
  run testing__validate_suites '{"a":{"runner":"tarpaulin","ignore":"src/bin/*"},"b":{"runner":"tarpaulin","ignore":["a","b"]},"c":{"runner":"llvm_cov","ignore":"x"},"d":{"runner":"llvm_cov","ignore":["x","y"]}}'
  assert_success
}

@test "validate_suites: cargo_args must be a list" {
  run testing__validate_suites '{"cov":{"runner":"tarpaulin","cargo_args":"--locked"}}'
  assert_failure
}

@test "validate_suites: a coverage suite rejects bats's layout fields" {
  run testing__validate_suites '{"cov":{"runner":"llvm_cov","root":"test"}}'
  assert_failure
}

@test "validate_suites: a coverage suite rejects a threshold, which belongs to the gate" {
  run testing__validate_suites '{"cov":{"runner":"llvm_cov","threshold":90}}'
  assert_failure
}

@test "validate_suites: both coverage runners accept default plus cargo's native strategy" {
  run testing__validate_suites '{"a":{"runner":"tarpaulin","discovery":["native","default"]},"b":{"runner":"llvm_cov","discovery":["native"]}}'
  assert_success
}

@test "suites_schema: the coverage runners inherit cargo's discovery enum" {
  local schema tarpaulin_enum llvm_enum
  schema="$(testing__suites_schema)"
  tarpaulin_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[] | select(.properties.runner.const == "tarpaulin") | .properties.discovery.items.enum')"
  llvm_enum="$(printf '%s' "$schema" | jq -c '.additionalProperties.oneOf[] | select(.properties.runner.const == "llvm_cov") | .properties.discovery.items.enum')"
  assert_equal "$(json_of "$tarpaulin_enum")" '["default","native"]'
  assert_equal "$(json_of "$llvm_enum")" '["default","native"]'
}
