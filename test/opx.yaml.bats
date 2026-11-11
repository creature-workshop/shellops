#!/usr/bin/env bats
# Covers lib/opx's YAML pair: a YAML document read into OPX (opx__from_yaml)
# against a fixture with every construct the reader takes, what it refuses,
# and OPX written back as YAML (opx__to_yaml), the value surviving the trip.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/opx/api.sh"
  FIXTURES="$SHELLOPS_DIR/lib/opx"
}

# The value of the YAML on stdin, as one line of JSON.
value_of() {
  opx__from_yaml | opx__to_json
}

# The value of the awkward document, on one line.
awkward() {
  value_of < "$FIXTURES/awkward.fixture.yaml"
}

@test "from_yaml: every construct the reader takes lands as the value the fixture spells" {
  run value_of < "$FIXTURES/awkward.fixture.yaml"
  assert_success
  assert_output "$(cat "$FIXTURES/awkward_yaml.fixture.json")"
}

@test "from_yaml: from one seed and unit, the OPX it writes is the OPX the same value's JSON writes, ids and all" {
  from_yaml="$(opx__from_yaml value pipeline 20260919 < "$FIXTURES/awkward.fixture.yaml")"
  from_json="$(opx__from_json value pipeline 20260919 < "$FIXTURES/awkward_yaml.fixture.json")"
  assert_equal "$from_yaml" "$from_json"
}

@test "from_yaml: a plain scalar is a null, a boolean or a number only when it is written as one" {
  variables="$(json_at "$(awkward)" .variables)"
  run shaped "$variables" depth .GIT_DEPTH nothing .nothing tilde .tilde clean .clean version '."plain version"'
  assert_struct '{"depth":1,"nothing":null,"tilde":null,"clean":true,"version":"1.2.3"}'
  assert_equal "$(type_at "$variables" .ratio)" number
  assert_equal "$(text_at "$variables" .ratio)" -1.5e3
}

@test "from_yaml: a quoted scalar is a string, its escapes read, and a '#' inside a value is no comment" {
  run shaped "$(json_at "$(awkward)" .variables)" version .version quoted '."single '"'"'quoted'"'"' key"' url .url escaped .escaped
  assert_struct '{"version":"1.0","quoted":"it'"'"'s plain","url":"http://example.com/a#b","escaped":"a \"quote\",\ta tab\nand a line"}'
}

@test "from_yaml: a flow collection on one line, nested, a member with no value null" {
  run shaped "$(awkward)" stages .stages flow .variables.flow empty_map '.variables."empty map"' empty_list '.variables."empty list"'
  assert_struct '{"stages":["build","test"],"flow":{"a":1,"b":["x","y, z"],"c":null},"empty_map":{},"empty_list":[]}'
}

@test "from_yaml: a literal block keeps its lines, a folded one joins them, and the mark says how it ends" {
  jobs="$(json_at "$(awkward)" .jobs)"
  assert_equal "$(count_at "$jobs" '.[0].script')" 3
  run shaped "$jobs" literal '.[0].script[1]' folded '.[0].script[2]' keep '.[1].keep' strip '.[1].strip'
  assert_struct '{"literal":"one\n  two # not a comment\n\nthree\n","folded":"folded onto one line\nand a second","keep":"kept\n\n","strip":"stripped"}'
}

@test "from_yaml: a sequence at its key's own indentation, one nested on a dash, and a mapping under a bare dash" {
  jobs="$(json_at "$(awkward)" .jobs)"
  assert_equal "$(plucked "$jobs" .name)" '["test","deploy"]'
  # The fixture's rule names a CI variable, which stays as written.
  # shellcheck disable=SC2016
  assert_equal "$(json_at "$jobs" '.[1].rules')" '[["nested","sequence"],{"if":"$CI_COMMIT_TAG"}]'
}

@test "from_yaml: a document that holds nothing is null, and a scalar document is the scalar" {
  run value_of <<< '# only a comment'
  assert_output 'null'

  run value_of <<< 'just text'
  assert_output '"just text"'
}

@test "from_yaml: refuses an anchor, an alias and a tag, naming the line" {
  run opx__from_yaml <<< 'a: &base 1'
  assert_failure
  assert_output --partial "yaml line 1: an anchor"

  run opx__from_yaml <<< 'a: *base'
  assert_failure
  assert_output --partial "yaml line 1: an alias"

  run opx__from_yaml <<< 'a: !reference [x, y]'
  assert_failure
  assert_output --partial "yaml line 1: a tag"
}

@test "from_yaml: refuses a merge key, naming the line" {
  run opx__from_yaml < "$FIXTURES/merge_key.fixture.yaml"
  assert_failure
  assert_output --partial "yaml line 4: a merge key"
}

@test "from_yaml: refuses a second document, naming the line" {
  run opx__from_yaml < "$FIXTURES/second_document.fixture.yaml"
  assert_failure
  assert_output --partial "yaml line 2: a second document"
}

@test "from_yaml: refuses a flow collection and a quoted scalar that run over lines" {
  run opx__from_yaml <<< 'a: [1,'
  assert_failure
  assert_output --partial "a flow collection that runs over lines"

  run opx__from_yaml <<< 'a: "open'
  assert_failure
  assert_output --partial "a quoted scalar that runs over lines"
}

@test "from_yaml: refuses a tab in the indentation and a line out of place in the tree" {
  run opx__from_yaml < "$FIXTURES/tab.fixture.yaml"
  assert_failure
  assert_output --partial "yaml line 2: a tab in the indentation"

  run opx__from_yaml < "$FIXTURES/out_of_place.fixture.yaml"
  assert_failure
  assert_output --partial "yaml line 3: out of place in the tree"
}

@test "to_yaml: the awkward value is written in block style as the fixture spells it" {
  run opx__to_yaml < <(opx__from_json < "$FIXTURES/awkward_yaml.fixture.json")
  assert_success
  assert_output "$(cat "$FIXTURES/written.fixture.yaml")"
}

@test "to_yaml: what it writes reads back as the same value, and writes the same again" {
  run value_of < "$FIXTURES/written.fixture.yaml"
  assert_output "$(cat "$FIXTURES/awkward_yaml.fixture.json")"

  run opx__to_yaml < <(opx__from_yaml < "$FIXTURES/written.fixture.yaml")
  assert_output "$(cat "$FIXTURES/written.fixture.yaml")"
}

@test "to_yaml: a string a reader would take for something else is quoted, and a safe one is plain" {
  run opx__to_yaml < <(opx__from_json <<< '["plain text","true","1.5","007","yes","","a: b","- x"," lead"]')
  assert_output "$(printf '%s\n' '- plain text' '- "true"' '- "1.5"' '- "007"' '- "yes"' '- ""' '- "a: b"' '- "- x"' '- " lead"')"
}

@test "to_yaml: the JSON fixture with every awkward key survives the trip through YAML" {
  run value_of < <(opx__to_yaml < "$FIXTURES/awkward.fixture.opx")
  assert_output "$(cat "$FIXTURES/awkward.fixture.json")"
}

@test "to_yaml: a scalar document is the scalar, and an empty collection its two characters" {
  run opx__to_yaml < <(opx__from_json <<< '"x"')
  assert_output 'x'

  run opx__to_yaml < <(opx__from_json <<< '[]')
  assert_struct '[]'
}
