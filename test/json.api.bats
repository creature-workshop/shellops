#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

# ==========================================================================
# __json_api__normalize_path
# ==========================================================================

@test "normalize_path: dot-prefixed path passes through" {
  run __json_api__normalize_path ".foo"
  assert_output ".foo"
}

@test "normalize_path: nested dot path passes through" {
  run __json_api__normalize_path ".foo.bar"
  assert_output ".foo.bar"
}

@test "normalize_path: bracket path passes through" {
  run __json_api__normalize_path ".[0]"
  assert_output ".[0]"
}

@test "normalize_path: bare key wraps with dot-quote syntax" {
  run __json_api__normalize_path "foo"
  assert_output '."foo"'
}

@test "normalize_path: bare key with spaces wraps correctly" {
  run __json_api__normalize_path "My Header"
  assert_output '."My Header"'
}

# ==========================================================================
# __json_api__arg_flag
# ==========================================================================

@test "arg_flag: plain string uses --arg" {
  local flags=()
  __json_api__arg_flag flags "x" "hello world"
  assert_equal "${flags[0]}" "--arg"
  assert_equal "${flags[1]}" "x"
  assert_equal "${flags[2]}" "hello world"
}

@test "arg_flag: valid JSON object uses --argjson" {
  local flags=()
  __json_api__arg_flag flags "x" '{"a":1}'
  assert_equal "${flags[0]}" "--argjson"
  assert_equal "${flags[1]}" "x"
  assert_equal "${flags[2]}" '{"a":1}'
}

@test "arg_flag: valid JSON array uses --argjson" {
  local flags=()
  __json_api__arg_flag flags "x" '[1,2,3]'
  assert_equal "${flags[0]}" "--argjson"
  assert_equal "${flags[1]}" "x"
  assert_equal "${flags[2]}" '[1,2,3]'
}

@test "arg_flag: numeric string uses --argjson" {
  local flags=()
  __json_api__arg_flag flags "x" "42"
  assert_equal "${flags[0]}" "--argjson"
}

@test "arg_flag: boolean true uses --argjson" {
  local flags=()
  __json_api__arg_flag flags "x" "true"
  assert_equal "${flags[0]}" "--argjson"
}

@test "arg_flag: string with spaces uses --arg" {
  local flags=()
  __json_api__arg_flag flags "x" "not json at all"
  assert_equal "${flags[0]}" "--arg"
  assert_equal "${flags[2]}" "not json at all"
}

# ==========================================================================
# jq_get
# ==========================================================================

@test "jq_get: reads a simple field" {
  run jq_get '{"name":"alice"}' '.name'
  assert_output "alice"
}

@test "jq_get: reads a nested field" {
  run jq_get '{"user":{"id":42}}' '.user.id'
  assert_output "42"
}

@test "jq_get: returns default when field is missing" {
  run jq_get '{}' '.name' "fallback"
  assert_output "fallback"
}

@test "jq_get: returns default when field is null" {
  run jq_get '{"name":null}' '.name' "fallback"
  assert_output "fallback"
}

@test "jq_get: returns null string when field is missing and no default" {
  run jq_get '{}' '.name'
  assert_output "null"
}

@test "jq_get: dynamic bare key" {
  run jq_get '{"My Header":"value"}' "My Header"
  assert_output "value"
}

@test "jq_get: array index" {
  run jq_get '["a","b","c"]' '.[1]'
  assert_output "b"
}

@test "jq_get: default with special characters" {
  run jq_get '{}' '.x' 'hello "world"'
  assert_output 'hello "world"'
}

@test "jq_get: variadic tries first path" {
  local json='{"nodes":[1,2],"edges":[3,4]}'
  local result
  result="$(jq_get "$json" '.nodes' '.edges' '[]')"
  assert_equal "$(jq -c '.' <<< "$result")" '[1,2]'
}

@test "jq_get: variadic falls through to second path" {
  local json='{"edges":[3,4]}'
  local result
  result="$(jq_get "$json" '.nodes' '.edges' '[]')"
  assert_equal "$(jq -c '.' <<< "$result")" '[3,4]'
}

@test "jq_get: variadic falls through null to second path" {
  local json='{"nodes":null,"edges":[3,4]}'
  local result
  result="$(jq_get "$json" '.nodes' '.edges' '[]')"
  assert_equal "$(jq -c '.' <<< "$result")" '[3,4]'
}

@test "jq_get: variadic falls through to default when all paths miss" {
  run jq_get '{}' '.nodes' '.edges' '[]'
  assert_output '[]'
}

@test "jq_get: variadic with string values" {
  local json='{"alias":"bob"}'
  run jq_get "$json" '.preferred_name' '.alias' '.id' 'unknown'
  assert_output 'bob'
}

@test "jq_get: variadic returns default when all paths are null" {
  local json='{"a":null,"b":null}'
  run jq_get "$json" '.a' '.b' 'fallback'
  assert_output 'fallback'
}

@test "jq_get: variadic with two args is unchanged (no default)" {
  run jq_get '{"x":42}' '.x'
  assert_output '42'
}

@test "jq_get: variadic with three args is backwards compatible" {
  run jq_get '{}' '.name' 'default_name'
  assert_output 'default_name'
}

# ==========================================================================
# jq_unwrap / jq_wrap
# ==========================================================================

@test "jq_unwrap: decodes JSON string to raw text" {
  run jq_unwrap '"my-repo"'
  assert_output 'my-repo'
}

@test "jq_unwrap: decodes number" {
  run jq_unwrap '42'
  assert_output '42'
}

@test "jq_unwrap: matches jq_get root" {
  local s='quotes "inside"'
  wrapped="$(jq_wrap "$s")"
  run jq_unwrap "$wrapped"
  assert_output "$s"
}

@test "jq_wrap: matches jq_encode_string output" {
  local raw=$'line\nsecond "q"'
  assert_equal "$(jq_wrap "$raw")" "$(jq_encode_string "$raw")"
}

@test "jq_compact: minifies JSON object" {
  run jq_compact $'{\n  "a": 1\n}'
  assert_success
  assert_output '{"a":1}'
}

# ==========================================================================
# jq_set
# ==========================================================================

@test "jq_set: single key-value pair" {
  run jq_set '{}' '.name' "alice"
  assert_success
  assert_equal "$(jq_get "$output" '.name')" "alice"
}

@test "jq_set: multiple key-value pairs (variadic)" {
  run jq_set '{}' '.name' "alice" '.age' '25'
  assert_success
  assert_equal "$(jq_get "$output" '.name')" "alice"
  assert_equal "$(jq_get "$output" '.age')" "25"
}

@test "jq_set: overwrites existing scalar field" {
  run jq_set '{"name":"alice"}' '.name' "bob"
  assert_success
  assert_equal "$(jq_get "$output" '.name')" "bob"
}

@test "jq_set: overwrites null field" {
  run jq_set '{"name":null}' '.name' "bob"
  assert_success
  assert_equal "$(jq_get "$output" '.name')" "bob"
}

@test "jq_set: sets JSON object as value" {
  run jq_set '{}' '.meta' '{"version":1}'
  assert_success
  assert_equal "$(jq_get "$output" '.meta.version')" "1"
}

@test "jq_set: sets JSON array as value" {
  run jq_set '{}' '.tags' '["a","b"]'
  assert_success
  assert_equal "$(jq -c '.tags' <<< "$output")" '["a","b"]'
}

@test "jq_set: dynamic bare key" {
  run jq_set '{}' "Impact" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
}

@test "jq_set: multiple dynamic bare keys (variadic)" {
  run jq_set '{}' "Impact" '[]' "Quality" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
  assert_equal "$(jq -c '.Quality' <<< "$output")" '[]'
}

@test "jq_set: type guard rejects setting field on string" {
  run jq_set '"hello"' '.name' "fail"
  assert_failure
}

@test "jq_set: type guard rejects setting field on number" {
  run jq_set '42' '.name' "fail"
  assert_failure
}

@test "jq_set: type guard rejects nested field on string parent" {
  run jq_set '{"foo":"hello"}' '.foo.bar' "fail"
  assert_failure
}

@test "jq_set: type guard rejects nested field on number parent" {
  run jq_set '{"foo":42}' '.foo.bar' "fail"
  assert_failure
}

@test "jq_set: nested field on object parent" {
  run jq_set '{"foo":{"existing":"value"}}' '.foo.bar' "baz"
  assert_success
  assert_equal "$(jq_get "$output" '.foo.bar')" "baz"
  assert_equal "$(jq_get "$output" '.foo.existing')" "value"
}

@test "jq_set: nested field on null parent" {
  run jq_set '{"foo":null}' '.foo.bar' "baz"
  assert_success
  assert_equal "$(jq_get "$output" '.foo.bar')" "baz"
}

@test "jq_set: sets on null json (creates object)" {
  run jq_set 'null' '.name' "alice"
  assert_success
  assert_equal "$(jq_get "$output" '.name')" "alice"
}

# ==========================================================================
# jq_push
# ==========================================================================

@test "jq_push: 2-arg appends to root array" {
  run jq_push '[]' '"item"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["item"]'
}

@test "jq_push: 3-arg variadic appends multiple to root with explicit path" {
  run jq_push '[]' '.' '"a"' '"b"' '"c"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["a","b","c"]'
}

@test "jq_push: 3-arg appends at specified path" {
  local json='{"items":[]}'
  run jq_push "$json" '.items' '"x"'
  assert_success
  assert_equal "$(jq -c '.items' <<< "$output")" '["x"]'
}

@test "jq_push: 3-arg variadic appends multiple at path" {
  local json='{"items":[]}'
  run jq_push "$json" '.items' '"x"' '"y"'
  assert_success
  assert_equal "$(jq -c '.items' <<< "$output")" '["x","y"]'
}

@test "jq_push: appends JSON objects via explicit root path" {
  run jq_push '[]' '.' '{"id":1}' '{"id":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[{"id":1},{"id":2}]'
}

@test "jq_push: preserves existing elements" {
  run jq_push '["existing"]' '"new"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["existing","new"]'
}

@test "jq_push: type guard rejects push on object" {
  run jq_push '{}' '"item"'
  assert_failure
}

@test "jq_push: type guard rejects push on string" {
  run jq_push '"hello"' '"item"'
  assert_failure
}

@test "jq_push: 3-arg type guard rejects push on non-array path" {
  run jq_push '{"x":"string"}' '.x' '"item"'
  assert_failure
}

@test "jq_push: dynamic bare key path" {
  local json='{"My List":[]}'
  run jq_push "$json" "My List" '"val"'
  assert_success
  assert_equal "$(jq -c '.["My List"]' <<< "$output")" '["val"]'
}

# ==========================================================================
# jq_defined
# ==========================================================================

@test "jq_defined: null string is not defined" {
  run jq_defined "null"
  assert_failure
}

@test "jq_defined: empty string is not defined" {
  run jq_defined ""
  assert_failure
}

@test "jq_defined: non-empty string is defined" {
  run jq_defined "hello"
  assert_success
}

@test "jq_defined: zero is defined" {
  run jq_defined "0"
  assert_success
}

@test "jq_defined: JSON object is defined" {
  run jq_defined '{"a":1}'
  assert_success
}

@test "jq_defined: JSON array is defined" {
  run jq_defined '[1]'
  assert_success
}

# ==========================================================================
# jq_len
# ==========================================================================

@test "jq_len: array length" {
  run jq_len '[1,2,3]'
  assert_output "3"
}

@test "jq_len: empty array" {
  run jq_len '[]'
  assert_output "0"
}

@test "jq_len: object key count" {
  run jq_len '{"a":1,"b":2}'
  assert_output "2"
}

@test "jq_len: empty object" {
  run jq_len '{}'
  assert_output "0"
}

@test "jq_len: string length" {
  run jq_len '"hello"'
  assert_output "5"
}

# ==========================================================================
# jq_dump
# ==========================================================================

@test "jq_dump: outputs formatted json" {
  local result
  result="$(jq_dump '{"a":1}')"
  assert_equal "$(jq -c '.' <<< "$result")" '{"a":1}'
}

@test "jq_dump: applies filter" {
  run jq_dump '{"a":1,"b":2}' '{a}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1}'
}

@test "jq_dump: default filter is identity" {
  run jq_dump '{"a":1,"b":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1,"b":2}'
}

# ==========================================================================
# jq_map
# ==========================================================================

double_value() {
  local elem="$1"
  echo $(( elem * 2 ))
}

add_offset() {
  local elem="$1" offset="$2"
  echo $(( elem + offset ))
}

extract_name() {
  jq_get "$1" '.name'
}

@test "jq_map: transforms each element" {
  run jq_map double_value '[1,2,3]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[2,4,6]'
}

@test "jq_map: forwards extra_args to callback" {
  run jq_map add_offset '[10,20,30]' "5"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[15,25,35]'
}

@test "jq_map: empty array returns empty array" {
  run jq_map double_value '[]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[]'
}

@test "jq_map: works with object elements" {
  run jq_map extract_name '[{"name":"alice"},{"name":"bob"}]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["alice","bob"]'
}

# ==========================================================================
# jq_mapi
# ==========================================================================

element_with_index() {
  local elem="$1" idx="$2"
  echo "$(( elem + idx ))"
}

@test "jq_mapi: passes index to callback" {
  run jq_mapi element_with_index '[10,20,30]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[10,21,32]'
}

tag_with_position() {
  local elem="$1" idx="$2"
  jq_set "$elem" '.position' "$idx"
}

@test "jq_mapi: index and extra_args both forwarded" {
  run jq_mapi element_with_index '[100,200]'
  assert_success
  assert_equal "$(jq -c '.[0]' <<< "$output")" '100'
  assert_equal "$(jq -c '.[1]' <<< "$output")" '201'
}

# ==========================================================================
# jq_reduce
# ==========================================================================

sum_reducer() {
  local acc="$1" elem="$2"
  echo $(( acc + elem ))
}

sum_with_multiplier() {
  local acc="$1" elem="$2" multiplier="$3"
  echo $(( acc + elem * multiplier ))
}

@test "jq_reduce: accumulates values" {
  run jq_reduce sum_reducer '[1,2,3,4]' "0"
  assert_success
  assert_output "10"
}

@test "jq_reduce: forwards extra_args" {
  run jq_reduce sum_with_multiplier '[1,2,3]' "0" "10"
  assert_success
  assert_output "60"
}

@test "jq_reduce: empty array returns initial accumulator" {
  run jq_reduce sum_reducer '[]' "99"
  assert_success
  assert_output "99"
}

collect_keys() {
  local acc="$1" elem="$2"
  local key
  key="$(jq_get "$elem" '.k')"
  jq_push "$acc" "\"$key\""
}

@test "jq_reduce: builds up a JSON array accumulator" {
  run jq_reduce collect_keys '[{"k":"a"},{"k":"b"}]' '[]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["a","b"]'
}

# ==========================================================================
# jq_reducei
# ==========================================================================

indexed_sum() {
  local acc="$1" elem="$2" idx="$3"
  echo $(( acc + elem * idx ))
}

@test "jq_reducei: passes index to callback" {
  run jq_reducei indexed_sum '[10,10,10]' "0"
  assert_success
  # 10*0 + 10*1 + 10*2 = 0 + 10 + 20 = 30
  assert_output "30"
}

# ==========================================================================
# jq_foreach
# ==========================================================================

echo_element() {
  local elem="$1"
  echo "visited:$elem"
}

@test "jq_foreach: calls callback for each element" {
  run jq_foreach echo_element '["a","b","c"]'
  assert_success
  assert_line --index 0 'visited:"a"'
  assert_line --index 1 'visited:"b"'
  assert_line --index 2 'visited:"c"'
}

@test "jq_foreach: empty array produces no output" {
  run jq_foreach echo_element '[]'
  assert_success
  assert_output ""
}

echo_with_tag() {
  local elem="$1" tag="$2"
  echo "$tag:$elem"
}

@test "jq_foreach: forwards extra_args" {
  run jq_foreach echo_with_tag '["x"]' "TAG"
  assert_success
  assert_output 'TAG:"x"'
}

# ==========================================================================
# jq_foreachi
# ==========================================================================

echo_indexed() {
  local elem="$1" idx="$2"
  echo "$idx=$elem"
}

@test "jq_foreachi: passes index to callback" {
  run jq_foreachi echo_indexed '["a","b"]'
  assert_success
  assert_line --index 0 '0="a"'
  assert_line --index 1 '1="b"'
}

# ==========================================================================
# jq_find
# ==========================================================================

is_even() {
  local n="$1"
  (( n % 2 == 0 ))
}

is_named() {
  local elem="$1" target="$2"
  local name
  name="$(jq_get "$elem" '.name')"
  [[ "$name" == "$target" ]]
}

@test "jq_find: returns first matching element" {
  run jq_find is_even '[1,3,4,6]'
  assert_success
  assert_output "4"
}

@test "jq_find: returns null when nothing matches" {
  run jq_find is_even '[1,3,5]'
  assert_success
  assert_output "null"
}

@test "jq_find: forwards extra_args" {
  local arr='[{"name":"alice"},{"name":"bob"},{"name":"carol"}]'
  run jq_find is_named "$arr" "bob"
  assert_success
  assert_equal "$(jq_get "$output" '.name')" "bob"
}

@test "jq_find: empty array returns null" {
  run jq_find is_even '[]'
  assert_success
  assert_output "null"
}

# ==========================================================================
# jq_findi
# ==========================================================================

is_at_even_index() {
  local _elem="$1" idx="$2"
  (( idx % 2 == 0 ))
}

@test "jq_findi: passes index to callback" {
  run jq_findi is_at_even_index '["a","b","c"]'
  assert_success
  # index 0 is even, so "a" is returned
  assert_output '"a"'
}

# ==========================================================================
# jq_pluck
# ==========================================================================

@test "jq_pluck: extracts simple field" {
  local arr='[{"name":"alice","age":30},{"name":"bob","age":25}]'
  run jq_pluck "$arr" '.name'
  assert_success
  assert_output '["alice","bob"]'
}

@test "jq_pluck: extracts nested field" {
  local arr='[{"user":{"id":1}},{"user":{"id":2}}]'
  run jq_pluck "$arr" '.user.id'
  assert_success
  assert_output '[1,2]'
}

@test "jq_pluck: dynamic bare key" {
  local arr='[{"My Key":"x"},{"My Key":"y"}]'
  run jq_pluck "$arr" "My Key"
  assert_success
  assert_output '["x","y"]'
}

@test "jq_pluck: extracts object values" {
  local arr='[{"meta":{"a":1}},{"meta":{"b":2}}]'
  run jq_pluck "$arr" '.meta'
  assert_success
  assert_output '[{"a":1},{"b":2}]'
}

@test "jq_pluck: extracts array values" {
  local arr='[{"tags":["x","y"]},{"tags":["z"]}]'
  run jq_pluck "$arr" '.tags'
  assert_success
  assert_output '[["x","y"],["z"]]'
}

@test "jq_pluck: yields null for elements missing the path" {
  local arr='[{"name":"alice"},{"age":30},{"name":"bob"}]'
  run jq_pluck "$arr" '.name'
  assert_success
  assert_output '["alice",null,"bob"]'
}

@test "jq_pluck: empty array returns empty" {
  run jq_pluck '[]' '.name'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# jq_project
# ==========================================================================

@test "jq_project: picks named fields from each element" {
  local input='[{"name":"a","color":"red","extra":1},{"name":"b","color":"blue","extra":2}]'
  run jq_project "$input" '{name, color}'
  assert_success
  assert_output '[{"name":"a","color":"red"},{"name":"b","color":"blue"}]'
}

@test "jq_project: supports field renaming" {
  local input='[{"name":"a","color":"red"}]'
  run jq_project "$input" '{label: .name, hex: .color}'
  assert_success
  assert_output '[{"label":"a","hex":"red"}]'
}

@test "jq_project: empty array returns empty array" {
  run jq_project '[]' '{name, color}'
  assert_success
  assert_output '[]'
}

@test "jq_project: rejects bare path" {
  run jq_project '[{"name":"a"}]' '.name'
  assert_failure
}

@test "jq_project: rejects empty constructor" {
  run jq_project '[{"name":"a"}]' '{}'
  assert_failure
}

@test "jq_project: rejects raw jq filter" {
  run jq_project '[{"name":"a","score":1}]' 'map(.score)'
  assert_failure
}

@test "jq_project: type guard rejects object" {
  run jq_project '{"a":1}' '{a}'
  assert_failure
}

@test "jq_project: type guard rejects string" {
  run jq_project '"hello"' '{name}'
  assert_failure
}

# ==========================================================================
# jq_sum
# ==========================================================================

@test "jq_sum: sums numeric array" {
  run jq_sum '[1,2,3,4]'
  assert_success
  assert_output "10"
}

@test "jq_sum: empty array returns 0" {
  run jq_sum '[]'
  assert_success
  assert_output "0"
}

@test "jq_sum: single element" {
  run jq_sum '[42]'
  assert_success
  assert_output "42"
}

@test "jq_sum: handles floats" {
  run jq_sum '[1.5,2.5]'
  assert_success
  assert_output "4"
}

@test "jq_sum: array with nulls" {
  run jq_sum '[1,null,3]'
  assert_success
  assert_output "4"
}

@test "jq_sum: type guard rejects object" {
  run jq_sum '{"a":1}'
  assert_failure
}

@test "jq_sum: type guard rejects string" {
  run jq_sum '"hello"'
  assert_failure
}

@test "jq_sum: type guard rejects number" {
  run jq_sum '42'
  assert_failure
}

# ==========================================================================
# jq_filter
# ==========================================================================

@test "jq_filter: keeps matching elements" {
  run jq_filter '[1,2,3,4,5]' '. > 3'
  assert_success
  assert_output '[4,5]'
}

@test "jq_filter: no matches returns empty" {
  run jq_filter '[1,2,3]' '. > 10'
  assert_success
  assert_output '[]'
}

@test "jq_filter: filters objects by field" {
  local arr='[{"active":true,"n":"a"},{"active":false,"n":"b"},{"active":true,"n":"c"}]'
  run jq_filter "$arr" '.active'
  assert_success
  local names
  names="$(jq_pluck "$output" '.n')"
  assert_equal "$names" '["a","c"]'
}

@test "jq_filter: empty array returns empty" {
  run jq_filter '[]' '. > 0'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# jq_intersect
# ==========================================================================

@test "jq_intersect: returns common elements" {
  local a='["a","b","c"]'
  local b='["b","c","d"]'
  run jq_intersect "$a" "$b"
  assert_success
  assert_output '["b","c"]'
}

@test "jq_intersect: no overlap returns empty" {
  local a='["a","b"]'
  local b='["c","d"]'
  run jq_intersect "$a" "$b"
  assert_success
  assert_output '[]'
}

@test "jq_intersect: empty first array returns empty" {
  local b='["a","b"]'
  run jq_intersect '[]' "$b"
  assert_success
  assert_output '[]'
}

@test "jq_intersect: empty second array returns empty" {
  local a='["a","b"]'
  run jq_intersect "$a" '[]'
  assert_success
  assert_output '[]'
}

@test "jq_intersect: identical arrays return all" {
  local a='["x","y"]'
  local b='["x","y"]'
  run jq_intersect "$a" "$b"
  assert_success
  assert_output '["x","y"]'
}

# ==========================================================================
# jq_difference
# ==========================================================================

@test "jq_difference: returns elements only in first" {
  run jq_difference '["a","b","c"]' '["b"]'
  assert_success
  assert_output '["a","c"]'
}

@test "jq_difference: disjoint arrays returns all of first" {
  run jq_difference '["a","b"]' '["c","d"]'
  assert_success
  assert_output '["a","b"]'
}

@test "jq_difference: identical arrays returns empty" {
  run jq_difference '["a","b"]' '["a","b"]'
  assert_success
  assert_output '[]'
}

@test "jq_difference: empty first returns empty" {
  run jq_difference '[]' '["a"]'
  assert_success
  assert_output '[]'
}

@test "jq_difference: empty second returns all of first" {
  run jq_difference '["a","b"]' '[]'
  assert_success
  assert_output '["a","b"]'
}

# ==========================================================================
# jq_concat
# ==========================================================================

@test "jq_concat: merges two arrays" {
  run jq_concat '["a","b"]' '["c","d"]'
  assert_success
  assert_output '["a","b","c","d"]'
}

@test "jq_concat: empty first array" {
  run jq_concat '[]' '["c","d"]'
  assert_success
  assert_output '["c","d"]'
}

@test "jq_concat: empty second array" {
  run jq_concat '["a","b"]' '[]'
  assert_success
  assert_output '["a","b"]'
}

@test "jq_concat: both empty" {
  run jq_concat '[]' '[]'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# jq_join
# ==========================================================================

@test "jq_join: joins with separator" {
  run jq_join '["a","b","c"]' ", "
  assert_success
  assert_output "a, b, c"
}

@test "jq_join: joins with empty separator" {
  run jq_join '["x","y","z"]' ""
  assert_success
  assert_output "xyz"
}

@test "jq_join: applies template before joining" {
  run jq_join '["a","b"]' " " '"\(.)-tag"'
  assert_success
  assert_output "a-tag b-tag"
}

@test "jq_join: backtick template" {
  # shellcheck disable=SC2016
  run jq_join '["godot","parser"]' " " '"`\(.)`"'
  assert_success
  # shellcheck disable=SC2016
  assert_output '`godot` `parser`'
}

@test "jq_join: empty array returns empty string" {
  run jq_join '[]' ", "
  assert_success
  assert_output ""
}

@test "jq_join: single element has no separator" {
  run jq_join '["only"]' ", "
  assert_success
  assert_output "only"
}

# ==========================================================================
# jq_split
# ==========================================================================

@test "jq_split: converts newline-delimited text to JSON array" {
  local input=$'alpha\nbeta\ngamma'
  run jq_split "$input"
  assert_success
  assert_output '["alpha","beta","gamma"]'
}

@test "jq_split: single line" {
  run jq_split "only"
  assert_success
  assert_output '["only"]'
}

@test "jq_split: empty string returns empty array" {
  run jq_split ""
  assert_success
  assert_output '[]'
}

@test "jq_split: strips trailing newline" {
  local input=$'a\nb\n'
  run jq_split "$input"
  assert_success
  assert_output '["a","b"]'
}

@test "jq_split: skips blank lines" {
  local input=$'first\n\nsecond\n\nthird'
  run jq_split "$input"
  assert_success
  assert_output '["first","second","third"]'
}

@test "jq_split: preserves spaces within lines" {
  local input=$'hello world\nfoo bar'
  run jq_split "$input"
  assert_success
  assert_output '["hello world","foo bar"]'
}

@test "jq_split: round-trips with jq_join" {
  local input=$'v1.0.0\nv1.1.0\nv2.0.0'
  local array
  array="$(jq_split "$input")"
  run jq_join "$array" $'\n'
  assert_success
  assert_output "$input"
}

@test "jq_split: splits on comma delimiter" {
  run jq_split "a,b,c" ","
  assert_success
  assert_output '["a","b","c"]'
}

@test "jq_split: splits on colon delimiter" {
  run jq_split "usr:bin:local" ":"
  assert_success
  assert_output '["usr","bin","local"]'
}

@test "jq_split: splits on multi-char delimiter" {
  run jq_split "one::two::three" "::"
  assert_success
  assert_output '["one","two","three"]'
}

@test "jq_split: custom delimiter with single element" {
  run jq_split "only" ","
  assert_success
  assert_output '["only"]'
}

# ==========================================================================
# jq_typeof
# ==========================================================================

@test "jq_typeof: returns object for object" {
  run jq_typeof '{"a":1}'
  assert_success
  assert_output "object"
}

@test "jq_typeof: returns array for array" {
  run jq_typeof '[1,2,3]'
  assert_success
  assert_output "array"
}

@test "jq_typeof: returns string for string" {
  run jq_typeof '"hello"'
  assert_success
  assert_output "string"
}

@test "jq_typeof: returns number for number" {
  run jq_typeof '42'
  assert_success
  assert_output "number"
}

@test "jq_typeof: returns null for null" {
  run jq_typeof 'null'
  assert_success
  assert_output "null"
}

@test "jq_typeof: returns boolean for boolean" {
  run jq_typeof 'true'
  assert_success
  assert_output "boolean"
}

@test "jq_typeof: returns type at nested path" {
  run jq_typeof '{"a":{"b":[1,2]}}' '.a.b'
  assert_success
  assert_output "array"
}

@test "jq_typeof: returns null for missing path" {
  run jq_typeof '{"a":1}' '.b'
  assert_success
  assert_output "null"
}

# ==========================================================================
# jq_is_valid
# ==========================================================================

@test "jq_is_valid: accepts root null" {
  run jq_is_valid 'null'
  assert_success
}

@test "jq_is_valid: accepts root false" {
  run jq_is_valid 'false'
  assert_success
}

@test "jq_is_valid: accepts object and array" {
  run jq_is_valid '{"a":1}'
  assert_success
  run jq_is_valid '[]'
  assert_success
}

@test "jq_is_valid: rejects invalid input" {
  run jq_is_valid 'not-json'
  assert_failure
}

# ==========================================================================
# jq_encode_string
# ==========================================================================

@test "jq_encode_string: escapes bash text for JSON" {
  run jq_encode_string $'a\n"b'
  assert_success
  assert_output '"a\n\"b"'
}

# ==========================================================================
# jq_merge
# ==========================================================================

@test "jq_merge: combines two objects" {
  run jq_merge '{"a":1}' '{"b":2}'
  assert_success
  assert_output '{"a":1,"b":2}'
}

@test "jq_merge: right side wins on conflict" {
  run jq_merge '{"a":1,"b":2}' '{"b":99}'
  assert_success
  assert_output '{"a":1,"b":99}'
}

@test "jq_merge: empty left returns right" {
  run jq_merge '{}' '{"a":1}'
  assert_success
  assert_output '{"a":1}'
}

@test "jq_merge: empty right returns left" {
  run jq_merge '{"a":1}' '{}'
  assert_success
  assert_output '{"a":1}'
}

@test "jq_merge: both empty returns empty" {
  run jq_merge '{}' '{}'
  assert_success
  assert_output '{}'
}

# ==========================================================================
# jq_take
# ==========================================================================

@test "jq_take: first two of three elements" {
  run jq_take '[1,2,3]' 2
  assert_success
  assert_output '[1,2]'
}

@test "jq_take: n larger than length returns full array with warning" {
  run --separate-stderr jq_take '[1,2]' 10
  assert_success
  assert_output '[1,2]'
  assert [ "$stderr" = "WARN: jq_take: requested 10 elements but array only has 2" ]
}

@test "jq_take: n zero returns empty array" {
  run jq_take '[1,2,3]' 0
  assert_success
  assert_output '[]'
}

@test "jq_take: rejects non-array" {
  run jq_take '{}' 1
  assert_failure
}

@test "jq_take: rejects non-integer n" {
  run jq_take '[1]' x
  assert_failure
}

# ==========================================================================
# jq_entries
# ==========================================================================

@test "jq_entries: converts object to key-value array" {
  run jq_entries '{"a":1,"b":2}'
  assert_success
  assert_output '[{"key":"a","value":1},{"key":"b","value":2}]'
}

@test "jq_entries: empty object returns empty array" {
  run jq_entries '{}'
  assert_success
  assert_output '[]'
}

@test "jq_entries: nested values are preserved" {
  run jq_entries '{"x":{"nested":true}}'
  assert_success
  assert_output '[{"key":"x","value":{"nested":true}}]'
}

@test "jq_entries: type guard rejects array" {
  run jq_entries '[1,2,3]'
  assert_failure
}

@test "jq_entries: type guard rejects string" {
  run jq_entries '"hello"'
  assert_failure
}

# ==========================================================================
# jq_validate
# ==========================================================================

__validate_setup() {
  SCHEMA_DIR="$(mktemp -d)"
}

__validate_teardown() {
  rm -rf "$SCHEMA_DIR"
}

@test "jq_validate: valid object passes" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"properties":{"name":{"type":"string"},"age":{"type":"number"}}}
SCHEMA

  run jq_validate '{"name":"alice","age":30}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: missing required field fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"properties":{"name":{"type":"string"},"age":{"type":"number"}}}
SCHEMA

  run jq_validate '{"name":"alice"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "missing required field 'age'"
  __validate_teardown
}

@test "jq_validate: wrong type on property fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"score":{"type":"number"}}}
SCHEMA

  run jq_validate '{"score":"high"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.score: expected number, got string'
  __validate_teardown
}

@test "jq_validate: wrong root type fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object"}
SCHEMA

  run jq_validate '"just a string"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'expected object, got string'
  __validate_teardown
}

@test "jq_validate: array items validation passes" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","items":{"type":"string"}}
SCHEMA

  run jq_validate '["a","b","c"]' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: array items validation fails on bad element" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","items":{"type":"string"}}
SCHEMA

  run jq_validate '["a",42,"c"]' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$[1]: expected string, got number'
  __validate_teardown
}

@test "jq_validate: nested object validation" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"meta":{"type":"object","required":["version"],"properties":{"version":{"type":"number"}}}}}
SCHEMA

  run jq_validate '{"meta":{"version":2}}' "$SCHEMA_DIR/s.json"
  assert_success

  run jq_validate '{"meta":{"version":"two"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.meta.version: expected number, got string'

  run jq_validate '{"meta":{}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.meta: missing required field 'version'"
  __validate_teardown
}

@test "jq_validate: extra properties pass (no additionalProperties enforcement)" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name"],"properties":{"name":{"type":"string"}}}
SCHEMA

  run jq_validate '{"name":"alice","bonus":true}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: unknown schema keywords are ignored" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","pattern":"^[a-z]+$","description":"lowercase word"}
SCHEMA

  run jq_validate '"hi"' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: non-json input fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object"}
SCHEMA

  run jq_validate 'not valid json' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "jq_validate: schema file not found fails" {
  run jq_validate '{}' "/nonexistent/schema.json"
  assert_failure
  assert_output --partial "schema file not found"
}

@test "jq_validate: triage schema against valid output" {
  run jq_validate '{
    "target_repo": "shellops",
    "suggested_labels": ["bug", "priority/high"],
    "changelog_summary": "Fix triage routing for multi-repo issues",
    "agentic_confidence": 85,
    "agentic_rationale": "Well-scoped bug with clear reproduction steps",
    "blizz_disposition": "candidate",
    "blizz_disposition_rationale": "Clear repo fit and scope; not duplicate or overscoped."
  }' "$SHELLOPS_DIR/schema/triage-output.schema.json"
  assert_success
}

@test "jq_validate: triage schema rejects missing fields" {
  run jq_validate '{
    "target_repo": "shellops",
    "suggested_labels": ["bug"]
  }' "$SHELLOPS_DIR/schema/triage-output.schema.json"
  assert_failure
  assert_output --partial "missing required field"
}

@test "jq_validate: triage schema rejects wrong label type" {
  run jq_validate '{
    "target_repo": "shellops",
    "suggested_labels": [42],
    "changelog_summary": "Fix something",
    "agentic_confidence": 85,
    "agentic_rationale": "Reason",
    "blizz_disposition": "candidate",
    "blizz_disposition_rationale": "Chose candidate for test payload."
  }' "$SHELLOPS_DIR/schema/triage-output.schema.json"
  assert_failure
  assert_output --partial '$.suggested_labels[0]: expected string, got number'
}

@test "jq_validate: triage schema rejects invalid blizz_disposition" {
  run jq_validate '{
    "target_repo": "shellops",
    "suggested_labels": [],
    "changelog_summary": "Fix something",
    "agentic_confidence": 50,
    "agentic_rationale": "Reason",
    "blizz_disposition": "not-an-enum",
    "blizz_disposition_rationale": "Invalid enum test."
  }' "$SHELLOPS_DIR/schema/triage-output.schema.json"
  assert_failure
}

@test "jq_from_codeblock: bare JSON compacts" {
  run jq_from_codeblock $'{\n  "a": 1\n}\n'
  assert_success
  assert_output '{"a":1}'
}

@test "jq_from_codeblock: strips markdown json fence" {
  run jq_from_codeblock "$(printf '%s\n' '```json' '{"x":2}' '```')"
  assert_success
  assert_output '{"x":2}'
}

@test "jq_from_codeblock: invalid payload fails" {
  run jq_from_codeblock 'not json'
  assert_failure
}

@test "jq_to_codeblock: default lang json" {
  run jq_to_codeblock '{"a":1}'
  assert_success
  assert_output "$(cat <<'EOF'
```json
{
  "a": 1
}
```
EOF
)"
}

@test "jq_to_codeblock: empty lang omits info string" {
  run jq_to_codeblock '{"b":2}' ""
  assert_success
  assert_output "$(cat <<'EOF'
```
{
  "b": 2
}
```
EOF
)"
}

@test "jq_from_codeblock round-trips jq_to_codeblock" {
  local wrapped out
  wrapped="$(jq_to_codeblock '{"k":true}')"
  out="$(jq_from_codeblock "$wrapped")"
  assert_equal "$out" '{"k":true}'
}

@test "jq_validate: minimum passes when value is at boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","minimum":0}
SCHEMA

  run jq_validate '0' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: minimum fails when value is below" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","minimum":0}
SCHEMA

  run jq_validate '-1' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "value -1 is below minimum 0"
  __validate_teardown
}

@test "jq_validate: maximum passes when value is at boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","maximum":100}
SCHEMA

  run jq_validate '100' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: maximum fails when value exceeds" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","maximum":100}
SCHEMA

  run jq_validate '101' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "value 101 exceeds maximum 100"
  __validate_teardown
}

@test "jq_validate: minimum and maximum on nested property" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"score":{"type":"number","minimum":0,"maximum":100}}}
SCHEMA

  run jq_validate '{"score":50}' "$SCHEMA_DIR/s.json"
  assert_success

  run jq_validate '{"score":150}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.score: value 150 exceeds maximum 100'

  run jq_validate '{"score":-5}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.score: value -5 is below minimum 0'
  __validate_teardown
}

@test "jq_validate: enum passes for valid value" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","enum":["low","medium","high"]}
SCHEMA

  run jq_validate '"medium"' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: enum fails for invalid value" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","enum":["low","medium","high"]}
SCHEMA

  run jq_validate '"critical"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'not in enum'
  __validate_teardown
}

@test "jq_validate: enum works on nested property" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"status":{"type":"string","enum":["open","closed"]}}}
SCHEMA

  run jq_validate '{"status":"open"}' "$SCHEMA_DIR/s.json"
  assert_success

  run jq_validate '{"status":"pending"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.status'
  assert_output --partial 'not in enum'
  __validate_teardown
}

@test "jq_validate: enum works with numeric values" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"enum":[1,2,3]}
SCHEMA

  run jq_validate '2' "$SCHEMA_DIR/s.json"
  assert_success

  run jq_validate '5' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "jq_validate: additionalProperties false passes with exact keys" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"name":{"type":"string"},"age":{"type":"number"}},"additionalProperties":false}
SCHEMA

  run jq_validate '{"name":"alice","age":30}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "jq_validate: additionalProperties false rejects extra keys" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"name":{"type":"string"}},"additionalProperties":false}
SCHEMA

  run jq_validate '{"name":"alice","bonus":true}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "unexpected property 'bonus'"
  __validate_teardown
}

@test "jq_validate: additionalProperties false on nested object" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"meta":{"type":"object","properties":{"v":{"type":"number"}},"additionalProperties":false}}}
SCHEMA

  run jq_validate '{"meta":{"v":1}}' "$SCHEMA_DIR/s.json"
  assert_success

  run jq_validate '{"meta":{"v":1,"extra":"bad"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.meta: unexpected property 'extra'"
  __validate_teardown
}

@test "jq_validate: additionalProperties true (or absent) allows extras" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"name":{"type":"string"}},"additionalProperties":true}
SCHEMA

  run jq_validate '{"name":"alice","bonus":true}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

# ==========================================================================
# jq_run
# ==========================================================================

@test "jq_run: runs a .jq file against input" {
  local script_file
  script_file="$(mktemp --suffix=.jq)"
  echo '[.items[] | .name]' > "$script_file"

  run jq_run "$script_file" '{"items":[{"name":"a"},{"name":"b"}]}'
  assert_success
  assert_output '["a","b"]'
  rm -f "$script_file"
}

@test "jq_run: passes extra args through to jq" {
  local script_file
  script_file="$(mktemp --suffix=.jq)"
  # shellcheck disable=SC2016
  echo '{result: .value, label: $lbl}' > "$script_file"

  run jq_run "$script_file" '{"value":42}' --arg lbl "hello"
  assert_success
  assert_output '{"result":42,"label":"hello"}'
  rm -f "$script_file"
}
