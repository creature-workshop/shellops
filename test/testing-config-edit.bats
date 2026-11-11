#!/usr/bin/env bats
# Covers testing__config_edit (lib/testing/dispatch.sh, lib/testing/config_edit.awk):
# which edits to a testing config only add or drop tests, which remap what an
# existing area or suite selects, and how far a remapping reaches: the head
# areas it changed, or the full suite.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/dispatch.sh"
}

BASE='{"areas":{"lib":{"source":"lib","full_suite":false,"tests":{"unit":["test/lib.bats"]},"areas":{"alpha":{"source":"lib/alpha","tests":{"unit":["test/alpha.bats"]}}}},"docs":{"source":"docs","tests":{}}},"suites":{"unit":{"runner":"bats","root":"test","glob":"*.bats"}}}'

@test "config_edit: an unchanged config is additive and adds nothing" {
  run testing__config_edit "$BASE" "$BASE"
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: a new area is additive and is named" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.lib.areas.beta '{"source": "lib/beta", "tests": {"unit": ["test/beta.bats"]}}')"
  assert_success
  assert_struct '{"kind":"additive","added_areas":["lib.beta"],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: a new test on an existing area is additive" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.lib.areas.alpha.tests.unit '["test/alpha.bats","test/alpha-more.bats"]')"
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: a new suite is additive" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .suites.engine '{"runner": "nextest"}')"
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: a first test on an inert area is additive" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.docs.tests '{"unit": ["test/docs.bats"]}')"
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: rewriting a shorthand area as its object form changes nothing" {
  run testing__config_edit \
    '{"areas":{"lib":{"source":"lib","areas":{"alpha":"lib/alpha"}}}}' \
    '{"areas":{"lib":{"source":"lib","areas":{"alpha":{"source":"lib/alpha"}}}}}'
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: a changed source path remaps the area" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.lib.areas.alpha.source '"lib/alpha2"')"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["area lib.alpha remapped"],"scope":"areas","widen_to":["lib.alpha"]}'
}

@test "config_edit: a flipped full_suite tag remaps the area and every child inheriting it" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.lib.full_suite 'true')"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["area lib remapped","area lib.alpha remapped"],"scope":"areas","widen_to":["lib","lib.alpha"]}'
}

@test "config_edit: an area declaring its tests empty where it declared none turns inert, which remaps it" {
  run testing__config_edit \
    '{"areas":{"lib":{"source":"lib","tests":{"unit":["test/lib.bats"]},"areas":{"alpha":{"source":"lib/alpha"}}}}}' \
    '{"areas":{"lib":{"source":"lib","tests":{"unit":["test/lib.bats"]},"areas":{"alpha":{"source":"lib/alpha","tests":{}}}}}}'
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["area lib.alpha remapped"],"scope":"areas","widen_to":["lib.alpha"]}'
}

@test "config_edit: a test dropped from an area is additive, since a dropped test runs nowhere" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.lib.areas.alpha.tests.unit '[]')"
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: a removed area whose path no area claims at head reaches the full suite" {
  run testing__config_edit "$BASE" "$(struct_without "$BASE" .areas docs)"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["area docs removed"],"scope":"full","widen_to":[]}'
}

@test "config_edit: a removed area whose path another area claims at head reaches that area" {
  run testing__config_edit "$BASE" "$(struct_without "$BASE" .areas.lib.areas alpha)"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["area lib.alpha removed"],"scope":"areas","widen_to":["lib"]}'
}

@test "config_edit: a setting change beside an area remap reaches the full suite" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .dispatch 'true' .areas.lib.areas.alpha.source '"lib/alpha2"')"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["area lib.alpha remapped","settings changed"],"scope":"full","widen_to":[]}'
}

@test "config_edit: a changed suite is a remapping" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .suites.unit.glob '"*.sh"')"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["suite unit changed"],"scope":"full","widen_to":[]}'
}

@test "config_edit: a removed suite is a remapping" {
  run testing__config_edit "$BASE" "$(struct_without "$BASE" .suites unit)"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["suite unit changed"],"scope":"full","widen_to":[]}'
}

@test "config_edit: a changed top-level setting is a remapping" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .dispatch 'true')"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":[],"remapped":["settings changed"],"scope":"full","widen_to":[]}'
}

@test "config_edit: a changed coverage gate is not a remapping, since selection never reads it" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .coverage '{"min": 80}' .areas.lib.coverage '{"min": 90}')"
  assert_success
  assert_struct '{"kind":"additive","added_areas":[],"remapped":[],"scope":"none","widen_to":[]}'
}

@test "config_edit: an addition beside a remapping is a remapping, with the addition still named" {
  run testing__config_edit "$BASE" "$(struct_with "$BASE" .areas.lib.areas.beta '{"source": "lib/beta"}' .areas.lib.areas.alpha.source '"lib/alpha2"')"
  assert_success
  assert_struct '{"kind":"remapping","added_areas":["lib.beta"],"remapped":["area lib.alpha remapped"],"scope":"areas","widen_to":["lib.alpha"]}'
}
