#!/usr/bin/env bats
# Covers lib/opx: a JSON value written as an OPX document and read back
# (api.sh), against a fixture with every awkward case, and the line reader
# an awk program loads to read OPX (lines.awk), through a driver that prints
# what it reads off each line.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/opx/api.sh"
  FIXTURES="$SHELLOPS_DIR/lib/opx"
  DRIVERS="$TEST_DIR/fixtures/opx"
}

# The lines on stdin with their ids taken off, an id being drawn at random.
without_ids() {
  cut -d' ' -f2-
}

# The awkward document as OPX, ids taken off.
awkward_nodes() {
  opx__from_json "$@" < "$FIXTURES/awkward.fixture.json" | without_ids
}

# Makes PROJ an owner whose boot carries <seed> as its doc seed.
owner_with_seed() {
  PROJ="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$PROJ/.ops"
  printf 'SHELLOPS_DOC_SEED=%s\n' "$1" > "$PROJ/.ops/boot"
}

# The driver's line for the node <id> of the awkward document.
line_of() {
  grep "^$1 " "$FIXTURES/awkward.fixture.opx" \
    | awk \
      -f "$FIXTURES/lines.awk" \
      -f "$DRIVERS/lines.awk"
}

@test "from_json: every awkward case lands as the fixture spells it" {
  run awkward_nodes
  assert_success
  assert_output "$(without_ids < "$FIXTURES/awkward.fixture.opx")"
}

@test "from_json: a key that is a bare role is written bare" {
  run awkward_nodes
  assert_line '1.tracer:string."strace"'
  assert_line '1.entry'
}

@test "from_json: a key that is no bare role is written quoted, on one line with its value" {
  run awkward_nodes
  assert_line '1."recorded_at":string."2026-09-18T20:00:00Z"'
  assert_line '4."test/a.bats"'
  assert_line '1."":string."an empty key"'
  assert_line '1."a \"quoted\" key: with.dots\nand a line":string."every mark a line is split on"'
}

@test "from_json: a key spelling the role of an array's elements is written quoted" {
  run awkward_nodes
  assert_line '1."item":string."a key the mapping keeps"'
}

@test "from_json: refuses an object that holds a key twice, naming the key" {
  run opx__from_json < "$FIXTURES/repeated_key.fixture.json"
  assert_failure
  assert_output --partial 'an object holds the key "a" twice'
}

@test "from_json: null, an empty object and an empty array are the three leaves the mapping adds" {
  run awkward_nodes
  assert_line '1.commit:null.null'
  assert_line '5.probes:array.empty'
  assert_line '5.notes:object.empty'
}

@test "from_json: a number keeps its text, an int when written as one" {
  run awkward_nodes
  assert_line '1.count:int.3'
  assert_line '1.ratio:number.-1.5e3'
}

@test "from_json: the root takes the role it is given" {
  run awkward_nodes map
  assert_line --index 0 '0.map'
}

@test "from_json: a scalar document is one leaf" {
  run without_ids < <(opx__from_json <<< '"x"')
  assert_output '0.value:string."x"'
}

@test "from_json: every id is five characters of the id alphabet, and none repeats in the document" {
  ids="$(opx__from_json < "$FIXTURES/awkward.fixture.json" | cut -d' ' -f1)"
  assert_equal "$(grep -c -v -E '^[a-zA-Z0-9_-]{5}$' <<< "$ids")" 0
  assert_equal "$(sort <<< "$ids" | uniq -d)" ""
}

@test "from_json: a seed draws the same ids on every write, so the fixture is its bytes" {
  run opx__from_json value "" 20260919 < "$FIXTURES/awkward.fixture.json"
  assert_output "$(cat "$FIXTURES/awkward.fixture.opx")"
}

@test "from_json: another seed draws other ids" {
  first="$(opx__from_json value "" 1 < "$FIXTURES/awkward.fixture.json")"
  second="$(opx__from_json value "" 2 < "$FIXTURES/awkward.fixture.json")"
  [ "$first" != "$second" ]
}

@test "from_json: with no seed named, the ids are drawn from the seed PROJ's compiled tree carries" {
  owner_with_seed 20260919
  run opx__from_json < "$FIXTURES/awkward.fixture.json"
  assert_output "$(cat "$FIXTURES/awkward.fixture.opx")"
}

@test "from_json: one seed draws the same ids for one unit, and different ids for another" {
  owner_with_seed 20260919
  first="$(opx__from_json value trace/map < "$FIXTURES/awkward.fixture.json")"
  again="$(opx__from_json value trace/map < "$FIXTURES/awkward.fixture.json")"
  other="$(opx__from_json value trace/audit < "$FIXTURES/awkward.fixture.json")"
  assert_equal "$first" "$again"
  [ "$first" != "$other" ]
}

@test "from_json: where PROJ carries no seed, two writes draw different ids" {
  PROJ="$BATS_TEST_TMPDIR/uncompiled"
  mkdir -p "$PROJ"
  first="$(opx__from_json < "$FIXTURES/awkward.fixture.json")"
  second="$(opx__from_json < "$FIXTURES/awkward.fixture.json")"
  [ "$first" != "$second" ]
}

@test "seed: the owner's seed is its boot's, and a tree compiled before the boot carried one still answers" {
  PROJ="$BATS_TEST_TMPDIR/owner"
  import__compiled_root "$PROJ"
  mkdir -p "$__import__compiled_root__path"
  printf '11\n' > "$__import__compiled_root__path/opx.seed"
  assert_equal "$(opx__seed__of_owner)" 11

  owner_with_seed 22
  assert_equal "$(opx__seed__of_owner)" 22
}

@test "seed: a minted seed is a number, and two are not the same" {
  run opx__seed__mint
  assert_output --regexp '^[0-9]+$'
  [ "$(opx__seed__mint)" != "$(opx__seed__mint)" ]
}

@test "from_json: what it writes reads back as the JSON it was given, byte for byte" {
  run opx__to_json < <(opx__from_json < "$FIXTURES/awkward.fixture.json")
  assert_output "$(cat "$FIXTURES/awkward.fixture.json")"
}

@test "from_json: refuses what is not one JSON value" {
  run opx__from_json <<< '{"a":'
  assert_failure
}

@test "to_json: the fixture reads back as the JSON it was written from, byte for byte" {
  run opx__to_json < "$FIXTURES/awkward.fixture.opx"
  assert_success
  assert_output "$(cat "$FIXTURES/awkward.fixture.json")"
}

@test "to_json: a scalar document reads back as the scalar" {
  run opx__to_json <<< 'aaaaa 0.value:string."x"'
  assert_output '"x"'
}

@test "to_json: refuses a line that is no OPX node, naming it" {
  run opx__to_json < "$FIXTURES/malformed.fixture.opx"
  assert_failure
  assert_output --partial "line 3: not an OPX node"
}

@test "to_json: refuses a line deeper than its place in the tree allows, naming it" {
  run opx__to_json < "$FIXTURES/too_deep.fixture.opx"
  assert_failure
  assert_output --partial "line 2: out of place in the tree"
}

@test "to_json: refuses a line under a leaf, naming it" {
  run opx__to_json < "$FIXTURES/under_a_leaf.fixture.opx"
  assert_failure
  assert_output --partial "line 3: under a leaf"
}

@test "to_json: refuses a key its object already holds, naming the line" {
  run opx__to_json < "$FIXTURES/repeated_key.fixture.opx"
  assert_failure
  assert_output --partial "line 3: a key its object already holds"
}

@test "to_json: refuses a member beside an array's items, naming the line" {
  run opx__to_json < "$FIXTURES/mixed_children.fixture.opx"
  assert_failure
  assert_output --partial "line 3: a member beside an array's items"
}

@test "to_json: refuses an empty document" {
  run opx__to_json < /dev/null
  assert_failure
  assert_output --partial "holds no value"
}

@test "lines: a composite reads as id, depth and role, and is no leaf" {
  run line_of oQSrk
  assert_output "$(printf 'oQSrk\t1\tsuites\t0\t\t')"
}

@test "lines: a leaf reads as id, depth, role, type and value, a bare value as written" {
  run line_of zJ1ms
  assert_output "$(printf 'zJ1ms\t1\tratio\t1\tnumber\t-1.5e3')"
}

@test "lines: a string value is unquoted and unescaped, a colon and a dot inside it left alone" {
  run line_of mGqmk
  assert_output "$(printf 'mGqmk\t1\trecorded_at\t1\tstring\t2026-09-18T20:00:00Z')"
}

@test "lines: a quoted role is unquoted and unescaped, and a colon, a dot and a quote inside it split nothing" {
  run line_of oz9Gn
  assert_output "$(printf 'oz9Gn\t1\ta "quoted" key: with.dots\nand a line\t1\tstring\tevery mark a line is split on')"
}

@test "lines: a quoted role on a composite reads as its text, and is no leaf" {
  run line_of b8igN
  assert_output "$(printf 'b8igN\t4\ttest/a.bats\t0\t\t')"
}

@test "lines: a consumer answers a question of the tree with rules alone" {
  run awk \
    -f "$FIXTURES/lines.awk" \
    -f "$DRIVERS/reads.awk" \
    -v test=test/a.bats \
    "$FIXTURES/awkward.fixture.opx"
  assert_output "$(printf 'lib/a.sh\ntest/a.bats')"
}
