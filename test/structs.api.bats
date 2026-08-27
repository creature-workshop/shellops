#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
}

# ==========================================================================
# __structs__normalize_path
# ==========================================================================

@test "normalize_path: dot-prefixed path passes through" {
  run __structs__normalize_path ".foo"
  assert_output ".foo"
}

@test "normalize_path: nested dot path passes through" {
  run __structs__normalize_path ".foo.bar"
  assert_output ".foo.bar"
}

@test "normalize_path: bracket path passes through" {
  run __structs__normalize_path ".[0]"
  assert_output ".[0]"
}

@test "normalize_path: bare key wraps with dot-quote syntax" {
  run __structs__normalize_path "foo"
  assert_output '."foo"'
}

@test "normalize_path: bare key with spaces wraps correctly" {
  run __structs__normalize_path "My Header"
  assert_output '."My Header"'
}

# ==========================================================================
# __structs__arg_flag
# ==========================================================================

@test "arg_flag: plain string uses --arg" {
  local flags=()
  __structs__arg_flag flags "x" "hello world"
  assert_equal "${flags[0]}" "--arg"
  assert_equal "${flags[1]}" "x"
  assert_equal "${flags[2]}" "hello world"
}

@test "arg_flag: valid JSON object uses --argjson" {
  local flags=()
  __structs__arg_flag flags "x" '{"a":1}'
  assert_equal "${flags[0]}" "--argjson"
  assert_equal "${flags[1]}" "x"
  assert_equal "${flags[2]}" '{"a":1}'
}

@test "arg_flag: valid JSON array uses --argjson" {
  local flags=()
  __structs__arg_flag flags "x" '[1,2,3]'
  assert_equal "${flags[0]}" "--argjson"
  assert_equal "${flags[1]}" "x"
  assert_equal "${flags[2]}" '[1,2,3]'
}

@test "arg_flag: numeric string uses --argjson" {
  local flags=()
  __structs__arg_flag flags "x" "42"
  assert_equal "${flags[0]}" "--argjson"
}

@test "arg_flag: boolean true uses --argjson" {
  local flags=()
  __structs__arg_flag flags "x" "true"
  assert_equal "${flags[0]}" "--argjson"
}

@test "arg_flag: string with spaces uses --arg" {
  local flags=()
  __structs__arg_flag flags "x" "not json at all"
  assert_equal "${flags[0]}" "--arg"
  assert_equal "${flags[2]}" "not json at all"
}

# ==========================================================================
# @get
# ==========================================================================

@test "@get: reads a simple field" {
  run @get '{"name":"alice"}' '.name'
  assert_output "alice"
}

@test "@get: reads a nested field" {
  run @get '{"user":{"id":42}}' '.user.id'
  assert_output "42"
}

@test "@get: returns default when field is missing" {
  run @get '{}' '.name' "fallback"
  assert_output "fallback"
}

@test "@get: returns default when field is null" {
  run @get '{"name":null}' '.name' "fallback"
  assert_output "fallback"
}

@test "@get: returns null string when field is missing and no default" {
  run @get '{}' '.name'
  assert_output "null"
}

@test "@get: dynamic bare key" {
  run @get '{"My Header":"value"}' "My Header"
  assert_output "value"
}

@test "@get: array index" {
  run @get '["a","b","c"]' '.[1]'
  assert_output "b"
}

@test "@get: default with special characters" {
  run @get '{}' '.x' 'hello "world"'
  assert_output 'hello "world"'
}

@test "@get: variadic tries first path" {
  local json='{"nodes":[1,2],"edges":[3,4]}'
  local result
  result="$(@get "$json" '.nodes' '.edges' '[]')"
  assert_equal "$(jq -c '.' <<< "$result")" '[1,2]'
}

@test "@get: variadic falls through to second path" {
  local json='{"edges":[3,4]}'
  local result
  result="$(@get "$json" '.nodes' '.edges' '[]')"
  assert_equal "$(jq -c '.' <<< "$result")" '[3,4]'
}

@test "@get: variadic falls through null to second path" {
  local json='{"nodes":null,"edges":[3,4]}'
  local result
  result="$(@get "$json" '.nodes' '.edges' '[]')"
  assert_equal "$(jq -c '.' <<< "$result")" '[3,4]'
}

@test "@get: variadic falls through to default when all paths miss" {
  run @get '{}' '.nodes' '.edges' '[]'
  assert_output '[]'
}

@test "@get: variadic with string values" {
  local json='{"alias":"bob"}'
  run @get "$json" '.preferred_name' '.alias' '.id' 'unknown'
  assert_output 'bob'
}

@test "@get: variadic returns default when all paths are null" {
  local json='{"a":null,"b":null}'
  run @get "$json" '.a' '.b' 'fallback'
  assert_output 'fallback'
}

@test "@get: variadic with two args is unchanged (no default)" {
  run @get '{"x":42}' '.x'
  assert_output '42'
}

@test "@get: variadic with three args is backwards compatible" {
  run @get '{}' '.name' 'default_name'
  assert_output 'default_name'
}

# ==========================================================================
# @unwrap / @wrap
# ==========================================================================

@test "@unwrap: decodes JSON string to raw text" {
  run @unwrap '"my-repo"'
  assert_output 'my-repo'
}

@test "@unwrap: decodes number" {
  run @unwrap '42'
  assert_output '42'
}

@test "@unwrap: matches @get root" {
  local s='quotes "inside"'
  wrapped="$(@wrap "$s")"
  run @unwrap "$wrapped"
  assert_output "$s"
}

@test "@unwrap: default pretty-prints a structured value" {
  run @unwrap '{"k":1}'
  assert_success
  assert_line --index 0 '{'
  assert_line --index 1 '  "k": 1'
  assert_line --index 2 '}'
}

@test "@unwrap: compact option emits single-line JSON for objects" {
  run @unwrap '{ "k": 1 }' "$(@obj '.compact' true)"
  assert_success
  assert_output '{"k":1}'
}

@test "@unwrap: compact option emits single-line JSON for arrays" {
  run @unwrap '[1, 2, 3]' "$(@obj '.compact' true)"
  assert_success
  assert_output '[1,2,3]'
}

@test "@unwrap: compact option still emits strings verbatim" {
  run @unwrap '"hello world"' "$(@obj '.compact' true)"
  assert_success
  assert_output 'hello world'
}

@test "@unwrap: compact option leaves scalars unchanged" {
  run @unwrap 'null' "$(@obj '.compact' true)"
  assert_success
  assert_output 'null'
}

@test "@wrap: matches @encode_string output" {
  local raw=$'line\nsecond "q"'
  assert_equal "$(@wrap "$raw")" "$(@encode_string "$raw")"
}

@test "@compact: minifies JSON object" {
  run @compact $'{\n  "a": 1\n}'
  assert_success
  assert_output '{"a":1}'
}

# ==========================================================================
# @set
# ==========================================================================

@test "@set: single key-value pair" {
  run @set '{}' '.name' "alice"
  assert_success
  assert_equal "$(@get "$output" '.name')" "alice"
}

@test "@set: multiple key-value pairs (variadic)" {
  run @set '{}' '.name' "alice" '.age' '25'
  assert_success
  assert_equal "$(@get "$output" '.name')" "alice"
  assert_equal "$(@get "$output" '.age')" "25"
}

@test "@set: overwrites existing scalar field" {
  run @set '{"name":"alice"}' '.name' "bob"
  assert_success
  assert_equal "$(@get "$output" '.name')" "bob"
}

@test "@set: overwrites null field" {
  run @set '{"name":null}' '.name' "bob"
  assert_success
  assert_equal "$(@get "$output" '.name')" "bob"
}

@test "@set: sets JSON object as value" {
  run @set '{}' '.meta' '{"version":1}'
  assert_success
  assert_equal "$(@get "$output" '.meta.version')" "1"
}

@test "@set: sets JSON array as value" {
  run @set '{}' '.tags' '["a","b"]'
  assert_success
  assert_equal "$(jq -c '.tags' <<< "$output")" '["a","b"]'
}

@test "@set: dynamic bare key" {
  run @set '{}' "Impact" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
}

@test "@set: multiple dynamic bare keys (variadic)" {
  run @set '{}' "Impact" '[]' "Quality" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
  assert_equal "$(jq -c '.Quality' <<< "$output")" '[]'
}

@test "@set: type guard rejects setting field on string" {
  run @set '"hello"' '.name' "fail"
  assert_failure
}

@test "@set: type guard rejects setting field on number" {
  run @set '42' '.name' "fail"
  assert_failure
}

@test "@set: type guard rejects nested field on string parent" {
  run @set '{"foo":"hello"}' '.foo.bar' "fail"
  assert_failure
}

@test "@set: type guard rejects nested field on number parent" {
  run @set '{"foo":42}' '.foo.bar' "fail"
  assert_failure
}

@test "@set: nested field on object parent" {
  run @set '{"foo":{"existing":"value"}}' '.foo.bar' "baz"
  assert_success
  assert_equal "$(@get "$output" '.foo.bar')" "baz"
  assert_equal "$(@get "$output" '.foo.existing')" "value"
}

@test "@set: nested field on null parent" {
  run @set '{"foo":null}' '.foo.bar' "baz"
  assert_success
  assert_equal "$(@get "$output" '.foo.bar')" "baz"
}

@test "@set: sets on null json (creates object)" {
  run @set 'null' '.name' "alice"
  assert_success
  assert_equal "$(@get "$output" '.name')" "alice"
}

# ==========================================================================
# @patch
# ==========================================================================

@test "@patch: a supplied value is written" {
  run @patch '{}' '.name' "alice"
  assert_success
  assert_equal "$(@get "$output" '.name')" "alice"
}

@test "@patch: an omitted value is not written as empty" {
  run @patch '{}' '.name' ""
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{}'
}

@test "@patch: an omitted value leaves the field as it was" {
  run @patch '{"name":"alice"}' '.name' ""
  assert_success
  assert_equal "$(@get "$output" '.name')" "alice"
}

@test "@patch: each pair is judged on its own" {
  run @patch '{}' '.name' "alice" '.nick' "" '.age' '25'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"name":"alice","age":25}'
}

@test "@patch: no pairs at all is the struct unchanged" {
  run @patch '{"name":"alice"}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"name":"alice"}'
}

@test "@patch: a JSON value is set as JSON, not as a string" {
  run @patch '{}' '.tags' '["a","b"]'
  assert_success
  assert_equal "$(jq -c '.tags' <<< "$output")" '["a","b"]'
}

@test "@patch: it inherits @set's type guard" {
  run @patch '"hello"' '.name' "fail"
  assert_failure
}

# ==========================================================================
# @push
# ==========================================================================

@test "@push: 2-arg appends to root array" {
  run @push '[]' '"item"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["item"]'
}

@test "@push: 3-arg variadic appends multiple to root with explicit path" {
  run @push '[]' '.' '"a"' '"b"' '"c"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["a","b","c"]'
}

@test "@push: 3-arg appends at specified path" {
  local json='{"items":[]}'
  run @push "$json" '.items' '"x"'
  assert_success
  assert_equal "$(jq -c '.items' <<< "$output")" '["x"]'
}

@test "@push: 3-arg variadic appends multiple at path" {
  local json='{"items":[]}'
  run @push "$json" '.items' '"x"' '"y"'
  assert_success
  assert_equal "$(jq -c '.items' <<< "$output")" '["x","y"]'
}

@test "@push: appends JSON objects via explicit root path" {
  run @push '[]' '.' '{"id":1}' '{"id":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[{"id":1},{"id":2}]'
}

@test "@push: preserves existing elements" {
  run @push '["existing"]' '"new"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["existing","new"]'
}

@test "@push: type guard rejects push on object" {
  run @push '{}' '"item"'
  assert_failure
}

@test "@push: type guard rejects push on string" {
  run @push '"hello"' '"item"'
  assert_failure
}

@test "@push: 3-arg type guard rejects push on non-array path" {
  run @push '{"x":"string"}' '.x' '"item"'
  assert_failure
}

@test "@push: dynamic bare key path" {
  local json='{"My List":[]}'
  run @push "$json" "My List" '"val"'
  assert_success
  assert_equal "$(jq -c '.["My List"]' <<< "$output")" '["val"]'
}

# ==========================================================================
# @obj
# ==========================================================================

@test "@obj: no args yields an empty object" {
  run @obj
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{}'
}

@test "@obj: single key/value pair" {
  run @obj '.runner' "bats"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"runner":"bats"}'
}

# ==========================================================================
# @arr
# ==========================================================================

@test "@arr: no args yields an empty array" {
  run @arr
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[]'
}

@test "@set: no pairs returns the input unchanged" {
  run @set '{"a":1}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1}'
}

@test "@arr: single element" {
  run @arr "alpha"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["alpha"]'
}

@test "@arr: multiple elements preserve order" {
  run @arr "alpha" "beta" "gamma"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["alpha","beta","gamma"]'
}

# ==========================================================================
# @true / @false / @null / @succeeds
# ==========================================================================

@test "@true / @false: the struct booleans" {
  assert_equal "$(@true)" 'true'
  assert_equal "$(@false)" 'false'
}

@test "@true / @false: structs reads them back as booleans" {
  assert_equal "$(@typeof "$(@true)")" 'boolean'
  assert_equal "$(@typeof "$(@false)")" 'boolean'
}

@test "@null: the struct null, read back as one" {
  assert_equal "$(@null)" 'null'
  assert_equal "$(@typeof "$(@null)")" 'null'
}

@test "@null: a value @defined refuses" {
  run @defined "$(@null)"
  assert_failure
}

@test "@is_true: the struct true succeeds" {
  run @is_true "$(@true)"
  assert_success
}

@test "@is_true: false, empty, and null fail" {
  run @is_true "$(@false)"
  assert_failure
  run @is_true ""
  assert_failure
  run @is_true "null"
  assert_failure
}

@test "@is_true: truthy stand-ins fail" {
  run @is_true 1
  assert_failure
  run @is_true yes
  assert_failure
  run @is_true TRUE
  assert_failure
}

@test "@is_false: the struct false succeeds" {
  run @is_false "$(@false)"
  assert_success
}

@test "@is_false: true fails" {
  run @is_false "$(@true)"
  assert_failure
}

@test "@is_false: falsey stand-ins fail" {
  run @is_false 0
  assert_failure
  run @is_false ""
  assert_failure
  run @is_false "null"
  assert_failure
}

@test "@succeeds: a command that exits zero is true" {
  run @succeeds [ alpha = alpha ]
  assert_success
  assert_output 'true'
}

@test "@succeeds: a command that exits non-zero is false" {
  run @succeeds [ alpha = beta ]
  assert_success
  assert_output 'false'
}

@test "@succeeds: the failing command does not take a set -e caller down" {
  run bash -c ". '$SHELLOPS_DIR/lib/structs/api.sh'; set -e; @succeeds false; echo reached"
  assert_success
  assert_line --index 0 'false'
  assert_line --index 1 'reached'
}

@test "@succeeds: stdin reaches the command" {
  assert_equal "$(printf 'alpha\n' | @succeeds grep -q alpha)" 'true'
  assert_equal "$(printf 'beta\n' | @succeeds grep -q alpha)" 'false'
}

# ==========================================================================
# @defined
# ==========================================================================

@test "@defined: null string is not defined" {
  run @defined "null"
  assert_failure
}

@test "@defined: empty string is not defined" {
  run @defined ""
  assert_failure
}

@test "@defined: non-empty string is defined" {
  run @defined "hello"
  assert_success
}

@test "@defined: zero is defined" {
  run @defined "0"
  assert_success
}

@test "@defined: JSON object is defined" {
  run @defined '{"a":1}'
  assert_success
}

@test "@defined: JSON array is defined" {
  run @defined '[1]'
  assert_success
}

# ==========================================================================
# @len
# ==========================================================================

@test "@len: array length" {
  run @len '[1,2,3]'
  assert_output "3"
}

@test "@len: empty array" {
  run @len '[]'
  assert_output "0"
}

@test "@len: object key count" {
  run @len '{"a":1,"b":2}'
  assert_output "2"
}

@test "@len: empty object" {
  run @len '{}'
  assert_output "0"
}

@test "@len: string length" {
  run @len '"hello"'
  assert_output "5"
}

# ==========================================================================
# @dump
# ==========================================================================

@test "@dump: outputs formatted json" {
  local result
  result="$(@dump '{"a":1}')"
  assert_equal "$(jq -c '.' <<< "$result")" '{"a":1}'
}

@test "@dump: applies filter" {
  run @dump '{"a":1,"b":2}' '{a}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1}'
}

@test "@dump: default filter is identity" {
  run @dump '{"a":1,"b":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1,"b":2}'
}

# ==========================================================================
# @map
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
  @get "$1" '.name'
}

@test "@map: transforms each element" {
  run @map double_value '[1,2,3]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[2,4,6]'
}

@test "@map: forwards extra_args to callback" {
  run @map add_offset '[10,20,30]' "5"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[15,25,35]'
}

@test "@map: empty array returns empty array" {
  run @map double_value '[]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[]'
}

@test "@map: works with object elements" {
  run @map extract_name '[{"name":"alice"},{"name":"bob"}]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["alice","bob"]'
}

# ==========================================================================
# @mapi
# ==========================================================================

element_with_index() {
  local elem="$1" idx="$2"
  echo "$(( elem + idx ))"
}

@test "@mapi: passes index to callback" {
  run @mapi element_with_index '[10,20,30]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[10,21,32]'
}

tag_with_position() {
  local elem="$1" idx="$2"
  @set "$elem" '.position' "$idx"
}

@test "@mapi: index and extra_args both forwarded" {
  run @mapi element_with_index '[100,200]'
  assert_success
  assert_equal "$(jq -c '.[0]' <<< "$output")" '100'
  assert_equal "$(jq -c '.[1]' <<< "$output")" '201'
}

# ==========================================================================
# @reduce
# ==========================================================================

sum_reducer() {
  local acc="$1" elem="$2"
  echo $(( acc + elem ))
}

sum_with_multiplier() {
  local acc="$1" elem="$2" multiplier="$3"
  echo $(( acc + elem * multiplier ))
}

@test "@reduce: accumulates values" {
  run @reduce sum_reducer '[1,2,3,4]' "0"
  assert_success
  assert_output "10"
}

@test "@reduce: forwards extra_args" {
  run @reduce sum_with_multiplier '[1,2,3]' "0" "10"
  assert_success
  assert_output "60"
}

@test "@reduce: empty array returns initial accumulator" {
  run @reduce sum_reducer '[]' "99"
  assert_success
  assert_output "99"
}

collect_keys() {
  local acc="$1" elem="$2"
  local key
  key="$(@get "$elem" '.k')"
  @push "$acc" "\"$key\""
}

@test "@reduce: builds up a JSON array accumulator" {
  run @reduce collect_keys '[{"k":"a"},{"k":"b"}]' '[]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["a","b"]'
}

# ==========================================================================
# @reducei
# ==========================================================================

indexed_sum() {
  local acc="$1" elem="$2" idx="$3"
  echo $(( acc + elem * idx ))
}

@test "@reducei: passes index to callback" {
  run @reducei indexed_sum '[10,10,10]' "0"
  assert_success
  # 10*0 + 10*1 + 10*2 = 0 + 10 + 20 = 30
  assert_output "30"
}

# ==========================================================================
# @foreach
# ==========================================================================

echo_element() {
  local elem="$1"
  echo "visited:$elem"
}

@test "@foreach: calls callback for each element" {
  run @foreach echo_element '["a","b","c"]'
  assert_success
  assert_line --index 0 'visited:"a"'
  assert_line --index 1 'visited:"b"'
  assert_line --index 2 'visited:"c"'
}

@test "@foreach: empty array produces no output" {
  run @foreach echo_element '[]'
  assert_success
  assert_output ""
}

echo_with_tag() {
  local elem="$1" tag="$2"
  echo "$tag:$elem"
}

@test "@foreach: forwards extra_args" {
  run @foreach echo_with_tag '["x"]' "TAG"
  assert_success
  assert_output 'TAG:"x"'
}

# Echoes each element it sees, then fails (status 3) on the sentinel "stop".
# Lets the tests prove iteration halts on the first failure rather than
# running to the end of the array.
visit_then_fail_on_stop() {
  local elem="$1"
  echo "saw:$elem"
  case "$elem" in
    *stop*) return 3 ;;
  esac
}

@test "@foreach: stops on first failing callback and propagates its status" {
  run @foreach visit_then_fail_on_stop '["a","stop","c"]'
  assert_failure 3
  # "c" never appears: iteration broke at "stop", it did not run to completion.
  assert_output 'saw:"a"
saw:"stop"'
}

@test "@foreach: returns success after iterating every element" {
  run @foreach visit_then_fail_on_stop '["a","b","c"]'
  assert_success
  assert_output 'saw:"a"
saw:"b"
saw:"c"'
}

@test "@foreach: propagates failure when callback fails on first element" {
  run @foreach visit_then_fail_on_stop '["stop","never"]'
  assert_failure 3
  assert_output 'saw:"stop"'
}

return_one() {
  return 1
}

@test "@foreach: propagates exact callback exit status" {
  run @foreach return_one '["x"]'
  assert_failure 1
}

@test "@foreach: delivers non-string JSON elements to callback" {
  run @foreach echo_element '[null,0,false,{"k":1}]'
  assert_success
  assert_line --index 0 'visited:null'
  assert_line --index 1 'visited:0'
  assert_line --index 2 'visited:false'
  assert_line --index 3 'visited:{"k":1}'
}

@test "@foreach: handles string elements with embedded newlines" {
  run @foreach echo_element '["line1\nline2"]'
  assert_success
  assert_output 'visited:"line1\nline2"'
}

@test "@foreach: propagates failure with extra_args forwarded" {
  run @foreach visit_then_fail_on_stop '["a","stop"]' "TAG"
  assert_failure 3
  assert_output 'saw:"a"
saw:"stop"'
}

# ==========================================================================
# @foreachi
# ==========================================================================

echo_indexed() {
  local elem="$1" idx="$2"
  echo "$idx=$elem"
}

@test "@foreachi: passes index to callback" {
  run @foreachi echo_indexed '["a","b"]'
  assert_success
  assert_line --index 0 '0="a"'
  assert_line --index 1 '1="b"'
}

# ==========================================================================
# @find
# ==========================================================================

is_even() {
  local n="$1"
  (( n % 2 == 0 ))
}

is_named() {
  local elem="$1" target="$2"
  local name
  name="$(@get "$elem" '.name')"
  [[ "$name" == "$target" ]]
}

@test "@find: returns first matching element" {
  run @find is_even '[1,3,4,6]'
  assert_success
  assert_output "4"
}

@test "@find: returns null when nothing matches" {
  run @find is_even '[1,3,5]'
  assert_success
  assert_output "null"
}

@test "@find: forwards extra_args" {
  local arr='[{"name":"alice"},{"name":"bob"},{"name":"carol"}]'
  run @find is_named "$arr" "bob"
  assert_success
  assert_equal "$(@get "$output" '.name')" "bob"
}

@test "@find: empty array returns null" {
  run @find is_even '[]'
  assert_success
  assert_output "null"
}

# ==========================================================================
# @findi
# ==========================================================================

is_at_even_index() {
  local _elem="$1" idx="$2"
  (( idx % 2 == 0 ))
}

@test "@findi: passes index to callback" {
  run @findi is_at_even_index '["a","b","c"]'
  assert_success
  # index 0 is even, so "a" is returned
  assert_output '"a"'
}

# ==========================================================================
# Nested iteration
#
# The verbs whose callbacks run in the caller's shell have to survive a
# callback that calls the same verb again: the inner loop owns the same
# globals as the outer one.
# ==========================================================================

foreach_inner_pair() {
  local elem="$1" tag="$2"
  echo "  $tag:$elem"
}

foreach_outer() {
  local elem="$1"
  echo "outer:$elem"
  @foreach foreach_inner_pair '["x","y"]' "inner"
}

@test "@foreach: a callback that iterates in turn does not derail the outer loop" {
  run @foreach foreach_outer '["a","b"]'
  assert_success
  assert_output 'outer:"a"
  inner:"x"
  inner:"y"
outer:"b"
  inner:"x"
  inner:"y"'
}

foreachi_outer() {
  local elem="$1" idx="$2"
  echo "outer $idx=$elem"
  @foreachi echo_indexed '["x","y"]'
}

@test "@foreachi: a callback that iterates in turn does not disturb the outer index" {
  run @foreachi foreachi_outer '["a","b"]'
  assert_success
  assert_line --index 0 'outer 0="a"'
  assert_line --index 3 'outer 1="b"'
}

# Searches a throwaway array before answering, so the outer @find has to hold
# its own candidate across the call.
find_even_after_searching() {
  local elem="$1"
  @find is_even '[7,9]' >/dev/null
  is_even "$elem"
}

@test "@find: a callback that searches in turn still returns the outer match" {
  run @find find_even_after_searching '[1,3,4,6]'
  assert_success
  assert_output "4"
}

@test "@find: a callback that searches in turn still returns null when nothing matches" {
  run @find find_even_after_searching '[1,3,5]'
  assert_success
  assert_output "null"
}

findi_at_index_two() {
  local _elem="$1" idx="$2"
  @findi is_at_even_index '["x","y"]' >/dev/null
  (( idx == 2 ))
}

@test "@findi: a callback that searches in turn still returns the outer match" {
  run @findi findi_at_index_two '["a","b","c"]'
  assert_success
  assert_output '"c"'
}

@test "@findi: a callback that searches in turn still returns null when nothing matches" {
  run @findi findi_at_index_two '["a","b"]'
  assert_success
  assert_output "null"
}

# ==========================================================================
# @pluck
# ==========================================================================

@test "@pluck: extracts simple field" {
  local arr='[{"name":"alice","age":30},{"name":"bob","age":25}]'
  run @pluck "$arr" '.name'
  assert_success
  assert_output '["alice","bob"]'
}

@test "@pluck: extracts nested field" {
  local arr='[{"user":{"id":1}},{"user":{"id":2}}]'
  run @pluck "$arr" '.user.id'
  assert_success
  assert_output '[1,2]'
}

@test "@pluck: dynamic bare key" {
  local arr='[{"My Key":"x"},{"My Key":"y"}]'
  run @pluck "$arr" "My Key"
  assert_success
  assert_output '["x","y"]'
}

@test "@pluck: extracts object values" {
  local arr='[{"meta":{"a":1}},{"meta":{"b":2}}]'
  run @pluck "$arr" '.meta'
  assert_success
  assert_output '[{"a":1},{"b":2}]'
}

@test "@pluck: extracts array values" {
  local arr='[{"tags":["x","y"]},{"tags":["z"]}]'
  run @pluck "$arr" '.tags'
  assert_success
  assert_output '[["x","y"],["z"]]'
}

@test "@pluck: yields null for elements missing the path" {
  local arr='[{"name":"alice"},{"age":30},{"name":"bob"}]'
  run @pluck "$arr" '.name'
  assert_success
  assert_output '["alice",null,"bob"]'
}

@test "@pluck: empty array returns empty" {
  run @pluck '[]' '.name'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# @project
# ==========================================================================

@test "@project: picks named fields from each element" {
  local input='[{"name":"a","color":"red","extra":1},{"name":"b","color":"blue","extra":2}]'
  run @project "$input" '{name, color}'
  assert_success
  assert_output '[{"name":"a","color":"red"},{"name":"b","color":"blue"}]'
}

@test "@project: supports field renaming" {
  local input='[{"name":"a","color":"red"}]'
  run @project "$input" '{label: .name, hex: .color}'
  assert_success
  assert_output '[{"label":"a","hex":"red"}]'
}

@test "@project: empty array returns empty array" {
  run @project '[]' '{name, color}'
  assert_success
  assert_output '[]'
}

@test "@project: rejects bare path" {
  run @project '[{"name":"a"}]' '.name'
  assert_failure
}

@test "@project: rejects empty constructor" {
  run @project '[{"name":"a"}]' '{}'
  assert_failure
}

@test "@project: rejects raw jq filter" {
  run @project '[{"name":"a","score":1}]' 'map(.score)'
  assert_failure
}

@test "@project: type guard rejects object" {
  run @project '{"a":1}' '{a}'
  assert_failure
}

@test "@project: type guard rejects string" {
  run @project '"hello"' '{name}'
  assert_failure
}

# ==========================================================================
# @sum
# ==========================================================================

@test "@sum: sums numeric array" {
  run @sum '[1,2,3,4]'
  assert_success
  assert_output "10"
}

@test "@sum: empty array returns 0" {
  run @sum '[]'
  assert_success
  assert_output "0"
}

@test "@sum: single element" {
  run @sum '[42]'
  assert_success
  assert_output "42"
}

@test "@sum: handles floats" {
  run @sum '[1.5,2.5]'
  assert_success
  assert_output "4"
}

@test "@sum: array with nulls" {
  run @sum '[1,null,3]'
  assert_success
  assert_output "4"
}

@test "@sum: type guard rejects object" {
  run @sum '{"a":1}'
  assert_failure
}

@test "@sum: type guard rejects string" {
  run @sum '"hello"'
  assert_failure
}

@test "@sum: type guard rejects number" {
  run @sum '42'
  assert_failure
}

# ==========================================================================
# @filter
# ==========================================================================

@test "@filter: keeps matching elements" {
  run @filter '[1,2,3,4,5]' '. > 3'
  assert_success
  assert_output '[4,5]'
}

@test "@filter: no matches returns empty" {
  run @filter '[1,2,3]' '. > 10'
  assert_success
  assert_output '[]'
}

@test "@filter: filters objects by field" {
  local arr='[{"active":true,"n":"a"},{"active":false,"n":"b"},{"active":true,"n":"c"}]'
  run @filter "$arr" '.active'
  assert_success
  local names
  names="$(@pluck "$output" '.n')"
  assert_equal "$names" '["a","c"]'
}

@test "@filter: empty array returns empty" {
  run @filter '[]' '. > 0'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# @intersect
# ==========================================================================

@test "@intersect: returns common elements" {
  local a='["a","b","c"]'
  local b='["b","c","d"]'
  run @intersect "$a" "$b"
  assert_success
  assert_output '["b","c"]'
}

@test "@intersect: no overlap returns empty" {
  local a='["a","b"]'
  local b='["c","d"]'
  run @intersect "$a" "$b"
  assert_success
  assert_output '[]'
}

@test "@intersect: empty first array returns empty" {
  local b='["a","b"]'
  run @intersect '[]' "$b"
  assert_success
  assert_output '[]'
}

@test "@intersect: empty second array returns empty" {
  local a='["a","b"]'
  run @intersect "$a" '[]'
  assert_success
  assert_output '[]'
}

@test "@intersect: identical arrays return all" {
  local a='["x","y"]'
  local b='["x","y"]'
  run @intersect "$a" "$b"
  assert_success
  assert_output '["x","y"]'
}

# ==========================================================================
# @difference
# ==========================================================================

@test "@difference: returns elements only in first" {
  run @difference '["a","b","c"]' '["b"]'
  assert_success
  assert_output '["a","c"]'
}

@test "@difference: disjoint arrays returns all of first" {
  run @difference '["a","b"]' '["c","d"]'
  assert_success
  assert_output '["a","b"]'
}

@test "@difference: identical arrays returns empty" {
  run @difference '["a","b"]' '["a","b"]'
  assert_success
  assert_output '[]'
}

@test "@difference: empty first returns empty" {
  run @difference '[]' '["a"]'
  assert_success
  assert_output '[]'
}

@test "@difference: empty second returns all of first" {
  run @difference '["a","b"]' '[]'
  assert_success
  assert_output '["a","b"]'
}

# ==========================================================================
# @concat
# ==========================================================================

@test "@concat: merges two arrays" {
  run @concat '["a","b"]' '["c","d"]'
  assert_success
  assert_output '["a","b","c","d"]'
}

@test "@concat: empty first array" {
  run @concat '[]' '["c","d"]'
  assert_success
  assert_output '["c","d"]'
}

@test "@concat: empty second array" {
  run @concat '["a","b"]' '[]'
  assert_success
  assert_output '["a","b"]'
}

@test "@concat: both empty" {
  run @concat '[]' '[]'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# @join
# ==========================================================================

@test "@join: joins with separator" {
  run @join '["a","b","c"]' ", "
  assert_success
  assert_output "a, b, c"
}

@test "@join: joins with empty separator" {
  run @join '["x","y","z"]' ""
  assert_success
  assert_output "xyz"
}

@test "@join: applies template before joining" {
  run @join '["a","b"]' " " '"\(.)-tag"'
  assert_success
  assert_output "a-tag b-tag"
}

@test "@join: backtick template" {
  # shellcheck disable=SC2016
  run @join '["godot","parser"]' " " '"`\(.)`"'
  assert_success
  # shellcheck disable=SC2016
  assert_output '`godot` `parser`'
}

@test "@join: empty array returns empty string" {
  run @join '[]' ", "
  assert_success
  assert_output ""
}

@test "@join: single element has no separator" {
  run @join '["only"]' ", "
  assert_success
  assert_output "only"
}

# ==========================================================================
# @split
# ==========================================================================

@test "@split: converts newline-delimited text to JSON array" {
  local input=$'alpha\nbeta\ngamma'
  run @split "$input"
  assert_success
  assert_output '["alpha","beta","gamma"]'
}

@test "@split: single line" {
  run @split "only"
  assert_success
  assert_output '["only"]'
}

@test "@split: empty string returns empty array" {
  run @split ""
  assert_success
  assert_output '[]'
}

@test "@split: strips trailing newline" {
  local input=$'a\nb\n'
  run @split "$input"
  assert_success
  assert_output '["a","b"]'
}

@test "@split: skips blank lines" {
  local input=$'first\n\nsecond\n\nthird'
  run @split "$input"
  assert_success
  assert_output '["first","second","third"]'
}

@test "@split: preserves spaces within lines" {
  local input=$'hello world\nfoo bar'
  run @split "$input"
  assert_success
  assert_output '["hello world","foo bar"]'
}

@test "@split: round-trips with @join" {
  local input=$'v1.0.0\nv1.1.0\nv2.0.0'
  local array
  array="$(@split "$input")"
  run @join "$array" $'\n'
  assert_success
  assert_output "$input"
}

@test "@split: splits on comma delimiter" {
  run @split "a,b,c" ","
  assert_success
  assert_output '["a","b","c"]'
}

@test "@split: splits on colon delimiter" {
  run @split "usr:bin:local" ":"
  assert_success
  assert_output '["usr","bin","local"]'
}

@test "@split: splits on multi-char delimiter" {
  run @split "one::two::three" "::"
  assert_success
  assert_output '["one","two","three"]'
}

@test "@split: custom delimiter with single element" {
  run @split "only" ","
  assert_success
  assert_output '["only"]'
}

# ==========================================================================
# @typeof
# ==========================================================================

@test "@typeof: returns object for object" {
  run @typeof '{"a":1}'
  assert_success
  assert_output "object"
}

@test "@typeof: returns array for array" {
  run @typeof '[1,2,3]'
  assert_success
  assert_output "array"
}

@test "@typeof: returns string for string" {
  run @typeof '"hello"'
  assert_success
  assert_output "string"
}

@test "@typeof: returns number for number" {
  run @typeof '42'
  assert_success
  assert_output "number"
}

@test "@typeof: returns null for null" {
  run @typeof 'null'
  assert_success
  assert_output "null"
}

@test "@typeof: returns boolean for boolean" {
  run @typeof 'true'
  assert_success
  assert_output "boolean"
}

@test "@typeof: returns type at nested path" {
  run @typeof '{"a":{"b":[1,2]}}' '.a.b'
  assert_success
  assert_output "array"
}

@test "@typeof: returns null for missing path" {
  run @typeof '{"a":1}' '.b'
  assert_success
  assert_output "null"
}

# ==========================================================================
# @is_valid
# ==========================================================================

@test "@is_valid: accepts root null" {
  run @is_valid 'null'
  assert_success
}

@test "@is_valid: accepts root false" {
  run @is_valid 'false'
  assert_success
}

@test "@is_valid: accepts object and array" {
  run @is_valid '{"a":1}'
  assert_success
  run @is_valid '[]'
  assert_success
}

@test "@is_valid: rejects invalid input" {
  run @is_valid 'not-json'
  assert_failure
}

# ==========================================================================
# @encode_string
# ==========================================================================

@test "@encode_string: escapes bash text for JSON" {
  run @encode_string $'a\n"b'
  assert_success
  assert_output '"a\n\"b"'
}

# ==========================================================================
# @merge
# ==========================================================================

@test "@merge: combines two objects" {
  run @merge '{"a":1}' '{"b":2}'
  assert_success
  assert_output '{"a":1,"b":2}'
}

@test "@merge: right side wins on conflict" {
  run @merge '{"a":1,"b":2}' '{"b":99}'
  assert_success
  assert_output '{"a":1,"b":99}'
}

@test "@merge: empty left returns right" {
  run @merge '{}' '{"a":1}'
  assert_success
  assert_output '{"a":1}'
}

@test "@merge: empty right returns left" {
  run @merge '{"a":1}' '{}'
  assert_success
  assert_output '{"a":1}'
}

@test "@merge: both empty returns empty" {
  run @merge '{}' '{}'
  assert_success
  assert_output '{}'
}

@test "@merge: arrays replace by default" {
  run @merge '{"t":["a"]}' '{"t":["c"]}'
  assert_success
  assert_output '{"t":["c"]}'
}

@test "@merge: arrays union de-dupes and sorts on conflict" {
  run @merge '{"t":["b","a"]}' '{"t":["a","c"]}' "$(@obj '.arrays' union)"
  assert_success
  assert_output '{"t":["a","b","c"]}'
}

@test "@merge: arrays concat keeps duplicates and order" {
  run @merge '{"t":["a"]}' '{"t":["a","b"]}' "$(@obj '.arrays' concat)"
  assert_success
  assert_output '{"t":["a","a","b"]}'
}

@test "@merge: explicit replace strategy matches the default" {
  run @merge '{"t":["a"]}' '{"t":["c"]}' "$(@obj '.arrays' replace)"
  assert_success
  assert_output '{"t":["c"]}'
}

@test "@merge: union only unions matching keys, others pass through" {
  run @merge '{"t":["a"],"keep":1}' '{"t":["b"],"add":2}' "$(@obj '.arrays' union)"
  assert_success
  assert_output '{"t":["a","b"],"keep":1,"add":2}'
}

@test "@merge: nounset-safe when called without an options object" {
  run bash -c "source \"\$SHELLOPS_DIR/.envrc\"; import \"\$SHELLOPS_DIR/lib/structs/api.sh\"; set -u; @merge '{\"a\":1}' '{\"b\":2}'"
  assert_success
  assert_output '{"a":1,"b":2}'
}

# ==========================================================================
# @deepmerge
# ==========================================================================

@test "@deepmerge: recursively merges nested objects" {
  run @deepmerge '{"a":{"x":1}}' '{"a":{"y":2}}'
  assert_success
  assert_output '{"a":{"x":1,"y":2}}'
}

@test "@deepmerge: right side wins on scalar conflict" {
  run @deepmerge '{"a":{"x":1}}' '{"a":{"x":9}}'
  assert_success
  assert_output '{"a":{"x":9}}'
}

@test "@deepmerge: shallow merge differs from @merge on nesting" {
  run @merge '{"a":{"x":1}}' '{"a":{"y":2}}'
  assert_success
  assert_output '{"a":{"y":2}}'
}

@test "@deepmerge: nested arrays replace by default" {
  run @deepmerge '{"a":{"t":["x"]}}' '{"a":{"t":["y"]}}'
  assert_success
  assert_output '{"a":{"t":["y"]}}'
}

@test "@deepmerge: union applies to nested arrays at any depth" {
  run @deepmerge '{"a":{"t":["x"]}}' '{"a":{"t":["y","x"]}}' "$(@obj '.arrays' union)"
  assert_success
  assert_output '{"a":{"t":["x","y"]}}'
}

@test "@deepmerge: nounset-safe when called without an options object" {
  run bash -c "source \"\$SHELLOPS_DIR/.envrc\"; import \"\$SHELLOPS_DIR/lib/structs/api.sh\"; set -u; @deepmerge '{\"a\":{\"x\":1}}' '{\"a\":{\"y\":2}}'"
  assert_success
  assert_output '{"a":{"x":1,"y":2}}'
}

# ==========================================================================
# @option / @option_is
# ==========================================================================

@test "@option: returns a present value" {
  run @option '{"arrays":"union"}' arrays replace
  assert_success
  assert_output 'union'
}

@test "@option: falls back to default when absent" {
  run @option '{}' arrays replace
  assert_success
  assert_output 'replace'
}

@test "@option: falls back to default when null" {
  run @option '{"arrays":null}' arrays replace
  assert_success
  assert_output 'replace'
}

@test "@option_is: true when the option matches" {
  run @option_is '{"arrays":"union"}' arrays union
  assert_success
}

@test "@option_is: false when the option differs" {
  run @option_is '{"arrays":"concat"}' arrays union
  assert_failure
}

@test "@option_is: false when the option is absent" {
  run @option_is '{}' arrays union
  assert_failure
}

# ==========================================================================
# @keys
# ==========================================================================

@test "@keys: returns object keys sorted" {
  run @keys '{"b":2,"a":1}'
  assert_success
  assert_output '["a","b"]'
}

@test "@keys: empty object returns empty array" {
  run @keys '{}'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# @scalar
# ==========================================================================

@test "@scalar: string passes through" {
  run @scalar '{"name":"alice"}' '.name'
  assert_success
  assert_output 'alice'
}

@test "@scalar: array yields first element" {
  run @scalar '{"tags":["x","y"]}' '.tags'
  assert_success
  assert_output 'x'
}

@test "@scalar: null/missing yields empty string" {
  run @scalar '{"a":1}' '.missing'
  assert_success
  assert_output ''
}

@test "@scalar: number is stringified" {
  run @scalar '{"n":42}' '.n'
  assert_success
  assert_output '42'
}

# ==========================================================================
# @take
# ==========================================================================

@test "@take: first two of three elements" {
  run @take '[1,2,3]' 2
  assert_success
  assert_output '[1,2]'
}

@test "@take: n larger than length returns full array with warning" {
  run --separate-stderr @take '[1,2]' 10
  assert_success
  assert_output '[1,2]'
  assert [ "$stderr" = "WARN: @take: requested 10 elements but array only has 2" ]
}

@test "@take: n zero returns empty array" {
  run @take '[1,2,3]' 0
  assert_success
  assert_output '[]'
}

@test "@take: rejects non-array" {
  run @take '{}' 1
  assert_failure
}

@test "@take: rejects non-integer n" {
  run @take '[1]' x
  assert_failure
}

# ==========================================================================
# @entries
# ==========================================================================

@test "@entries: converts object to key-value array" {
  run @entries '{"a":1,"b":2}'
  assert_success
  assert_output '[{"key":"a","value":1},{"key":"b","value":2}]'
}

@test "@entries: empty object returns empty array" {
  run @entries '{}'
  assert_success
  assert_output '[]'
}

@test "@entries: nested values are preserved" {
  run @entries '{"x":{"nested":true}}'
  assert_success
  assert_output '[{"key":"x","value":{"nested":true}}]'
}

@test "@entries: type guard rejects array" {
  run @entries '[1,2,3]'
  assert_failure
}

@test "@entries: type guard rejects string" {
  run @entries '"hello"'
  assert_failure
}

# ==========================================================================
# @validate
# ==========================================================================

__validate_setup() {
  SCHEMA_DIR="$(mktemp -d)"
}

__validate_teardown() {
  rm -rf "$SCHEMA_DIR"
}

@test "@validate: valid object passes" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"properties":{"name":{"type":"string"},"age":{"type":"number"}}}
SCHEMA

  run @validate '{"name":"alice","age":30}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: missing required field fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"properties":{"name":{"type":"string"},"age":{"type":"number"}}}
SCHEMA

  run @validate '{"name":"alice"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "missing required field 'age'"
  __validate_teardown
}

@test "@validate: wrong type on property fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"score":{"type":"number"}}}
SCHEMA

  run @validate '{"score":"high"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.score: expected number, got string'
  __validate_teardown
}

@test "@validate: wrong root type fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object"}
SCHEMA

  run @validate '"just a string"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'expected object, got string'
  __validate_teardown
}

@test "@validate: array items validation passes" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","items":{"type":"string"}}
SCHEMA

  run @validate '["a","b","c"]' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: array items validation fails on bad element" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","items":{"type":"string"}}
SCHEMA

  run @validate '["a",42,"c"]' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$[1]: expected string, got number'
  __validate_teardown
}

@test "@validate: nested object validation" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"meta":{"type":"object","required":["version"],"properties":{"version":{"type":"number"}}}}}
SCHEMA

  run @validate '{"meta":{"version":2}}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"meta":{"version":"two"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.meta.version: expected number, got string'

  run @validate '{"meta":{}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.meta: missing required field 'version'"
  __validate_teardown
}

@test "@validate: extra properties pass (no additionalProperties enforcement)" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name"],"properties":{"name":{"type":"string"}}}
SCHEMA

  run @validate '{"name":"alice","bonus":true}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: unknown schema keywords are ignored" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","pattern":"^[a-z]+$","description":"lowercase word"}
SCHEMA

  run @validate '"hi"' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: non-json input fails" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object"}
SCHEMA

  run @validate 'not valid json' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: schema file not found fails" {
  run @validate '{}' "/nonexistent/schema.json"
  assert_failure
  assert_output --partial "schema file not found"
}

@test "@validate: triage schema against valid output" {
  run @validate '{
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

@test "@validate: triage schema rejects missing fields" {
  run @validate '{
    "target_repo": "shellops",
    "suggested_labels": ["bug"]
  }' "$SHELLOPS_DIR/schema/triage-output.schema.json"
  assert_failure
  assert_output --partial "missing required field"
}

@test "@validate: triage schema rejects wrong label type" {
  run @validate '{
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

@test "@validate: triage schema rejects invalid blizz_disposition" {
  run @validate '{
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

# ==========================================================================
# @validate: full error reporting
# ==========================================================================

@test "@validate: reports every error in one pass" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"additionalProperties":false,
 "properties":{"name":{"type":"string"},"age":{"type":"number"},
 "tags":{"type":"array","items":{"type":"string"}}}}
SCHEMA

  run @validate '{"name":42,"tags":["a",7],"bonus":true}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "\$: missing required field 'age'"
  assert_output --partial '$.name: expected string, got number'
  assert_output --partial '$.tags[1]: expected string, got number'
  assert_output --partial "\$: unexpected property 'bonus'"
  __validate_teardown
}

@test "@validate: required lists every missing field, in schema order" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["alpha","beta","gamma"]}
SCHEMA

  run @validate '{"beta":1}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_line --index 0 "\$: missing required field 'alpha'"
  assert_line --index 1 "\$: missing required field 'gamma'"
  [ "${#lines[@]}" -eq 2 ]
  __validate_teardown
}

@test "@validate: additionalProperties false lists every unexpected property" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","additionalProperties":false,"properties":{"known":{"type":"string"}}}
SCHEMA

  run @validate '{"known":"ok","one":1,"two":2}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_line --index 0 "\$: unexpected property 'one'"
  assert_line --index 1 "\$: unexpected property 'two'"
  [ "${#lines[@]}" -eq 2 ]
  __validate_teardown
}

@test "@validate: errors nested under a property carry their own path" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"meta":{"type":"object","required":["a","b"]}}}
SCHEMA

  run @validate '{"meta":{}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_line --index 0 "\$.meta: missing required field 'a'"
  assert_line --index 1 "\$.meta: missing required field 'b'"
  [ "${#lines[@]}" -eq 2 ]
  __validate_teardown
}

@test "@validate: identical errors from allOf branches are reported once" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"allOf":[{"type":"object","required":["id"]},{"type":"object","required":["id"]}]}
SCHEMA

  run @validate '{}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_line --index 0 "\$: missing required field 'id'"
  [ "${#lines[@]}" -eq 1 ]
  __validate_teardown
}

@test "@validate: a valid value still reports nothing" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["a","b"],"additionalProperties":false,
 "properties":{"a":{"type":"string"},"b":{"type":"number"}}}
SCHEMA

  run @validate '{"a":"x","b":1}' "$SCHEMA_DIR/s.json"
  assert_success
  assert_output ''
  __validate_teardown
}

# ==========================================================================
# @load
# ==========================================================================

__load_setup() {
  LOAD_DIR="$(mktemp -d)"
}

__load_teardown() {
  rm -rf "$LOAD_DIR"
}

@test "@load: reads and validates a JSON file" {
  __load_setup
  cat > "$LOAD_DIR/data.json" <<'JSON'
{"name":"alice","age":30}
JSON
  cat > "$LOAD_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"properties":{"name":{"type":"string"},"age":{"type":"number"}}}
SCHEMA

  run @load "$LOAD_DIR/data.json" "$LOAD_DIR/s.json"
  assert_success
  assert_output '{"name":"alice","age":30}'
  __load_teardown
}

@test "@load: schema validation failure" {
  __load_setup
  cat > "$LOAD_DIR/data.json" <<'JSON'
{"name":"alice"}
JSON
  cat > "$LOAD_DIR/s.json" <<'SCHEMA'
{"type":"object","required":["name","age"],"properties":{"name":{"type":"string"},"age":{"type":"number"}}}
SCHEMA

  run @load "$LOAD_DIR/data.json" "$LOAD_DIR/s.json"
  assert_failure
  assert_output --partial "missing required field 'age'"
  __load_teardown
}

@test "@load: data file not found fails" {
  run @load "/nonexistent/data.json" "/nonexistent/schema.json"
  assert_failure
  assert_output --partial "data file not found"
}

@test "@load: invalid JSON fails" {
  __load_setup
  printf 'not json' > "$LOAD_DIR/data.json"
  cat > "$LOAD_DIR/s.json" <<'SCHEMA'
{"type":"object"}
SCHEMA

  run @load "$LOAD_DIR/data.json" "$LOAD_DIR/s.json"
  assert_failure
  assert_output --partial "invalid JSON"
  __load_teardown
}

@test "@from_codeblock: bare JSON compacts" {
  run @from_codeblock $'{\n  "a": 1\n}\n'
  assert_success
  assert_output '{"a":1}'
}

@test "@from_codeblock: strips markdown json fence" {
  run @from_codeblock "$(printf '%s\n' '```json' '{"x":2}' '```')"
  assert_success
  assert_output '{"x":2}'
}

@test "@from_codeblock: invalid payload fails" {
  run @from_codeblock 'not json'
  assert_failure
}

@test "@to_codeblock: default lang json" {
  run @to_codeblock '{"a":1}'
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

@test "@to_codeblock: empty lang omits info string" {
  run @to_codeblock '{"b":2}' ""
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

@test "@from_codeblock round-trips @to_codeblock" {
  local wrapped out
  wrapped="$(@to_codeblock '{"k":true}')"
  out="$(@from_codeblock "$wrapped")"
  assert_equal "$out" '{"k":true}'
}

@test "@validate: minimum passes when value is at boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","minimum":0}
SCHEMA

  run @validate '0' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: minimum fails when value is below" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","minimum":0}
SCHEMA

  run @validate '-1' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "value -1 is below minimum 0"
  __validate_teardown
}

@test "@validate: maximum passes when value is at boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","maximum":100}
SCHEMA

  run @validate '100' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: maximum fails when value exceeds" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","maximum":100}
SCHEMA

  run @validate '101' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "value 101 exceeds maximum 100"
  __validate_teardown
}

@test "@validate: minimum and maximum on nested property" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"score":{"type":"number","minimum":0,"maximum":100}}}
SCHEMA

  run @validate '{"score":50}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"score":150}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.score: value 150 exceeds maximum 100'

  run @validate '{"score":-5}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.score: value -5 is below minimum 0'
  __validate_teardown
}

@test "@validate: enum passes for valid value" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","enum":["low","medium","high"]}
SCHEMA

  run @validate '"medium"' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: enum fails for invalid value" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","enum":["low","medium","high"]}
SCHEMA

  run @validate '"critical"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'not in enum'
  __validate_teardown
}

@test "@validate: enum works on nested property" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"status":{"type":"string","enum":["open","closed"]}}}
SCHEMA

  run @validate '{"status":"open"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"status":"pending"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.status'
  assert_output --partial 'not in enum'
  __validate_teardown
}

@test "@validate: enum works with numeric values" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"enum":[1,2,3]}
SCHEMA

  run @validate '2' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '5' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: additionalProperties false passes with exact keys" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"name":{"type":"string"},"age":{"type":"number"}},"additionalProperties":false}
SCHEMA

  run @validate '{"name":"alice","age":30}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: additionalProperties false rejects extra keys" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"name":{"type":"string"}},"additionalProperties":false}
SCHEMA

  run @validate '{"name":"alice","bonus":true}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "unexpected property 'bonus'"
  __validate_teardown
}

@test "@validate: additionalProperties false on nested object" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"meta":{"type":"object","properties":{"v":{"type":"number"}},"additionalProperties":false}}}
SCHEMA

  run @validate '{"meta":{"v":1}}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"meta":{"v":1,"extra":"bad"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.meta: unexpected property 'extra'"
  __validate_teardown
}

@test "@validate: additionalProperties true (or absent) allows extras" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"name":{"type":"string"}},"additionalProperties":true}
SCHEMA

  run @validate '{"name":"alice","bonus":true}' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

# ==========================================================================
# @validate: expanded JSON Schema coverage
# ==========================================================================

@test "@validate: minLength rejects short strings" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","minLength":3}
SCHEMA

  run @validate '"ok"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "string length 2 is below minLength 3"

  run @validate '"fine"' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: maxLength rejects long strings" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","maxLength":3}
SCHEMA

  run @validate '"toolong"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "string length 7 exceeds maxLength 3"
  __validate_teardown
}

@test "@validate: pattern rejects non-matching strings" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","pattern":"^[0-9]+\\.[0-9]+\\.[0-9]+$"}
SCHEMA

  run @validate '"1.2.3"' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '"v1.2"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not match pattern"
  __validate_teardown
}

@test "@validate: const requires an exact value" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"const":"v1"}
SCHEMA

  run @validate '"v1"' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '"v2"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not equal const"
  __validate_teardown
}

@test "@validate: exclusiveMinimum rejects the boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","exclusiveMinimum":0}
SCHEMA

  run @validate '0' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "is not above exclusiveMinimum 0"

  run @validate '1' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: exclusiveMaximum rejects the boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","exclusiveMaximum":10}
SCHEMA

  run @validate '10' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "is not below exclusiveMaximum 10"
  __validate_teardown
}

@test "@validate: multipleOf rejects non-multiples" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","multipleOf":5}
SCHEMA

  run @validate '10' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '7' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "is not a multiple of 5"
  __validate_teardown
}

@test "@validate: maxItems rejects oversized arrays" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","maxItems":2}
SCHEMA

  run @validate '[1,2,3]' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "array has 3 items, maximum is 2"
  __validate_teardown
}

@test "@validate: uniqueItems rejects duplicates" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","uniqueItems":true}
SCHEMA

  run @validate '[1,2,2]' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "array items are not unique"

  run @validate '[1,2,3]' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: type accepts a list of allowed types" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":["string","null"]}
SCHEMA

  run @validate '"hi"' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate 'null' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '42' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: integer type accepts integral numbers only" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"integer"}
SCHEMA

  run @validate '5' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '5.5' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "expected integer, got number"
  __validate_teardown
}

@test "@validate: patternProperties validates matching keys" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","patternProperties":{"^x-":{"type":"string"}}}
SCHEMA

  run @validate '{"x-name":"ok"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x-name":42}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.x-name: expected string, got number'
  __validate_teardown
}

@test "@validate: additionalProperties schema validates extra keys" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"id":{"type":"string"}},"additionalProperties":{"type":"number"}}
SCHEMA

  run @validate '{"id":"a","count":3}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"id":"a","count":"three"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.count: expected number, got string'
  __validate_teardown
}

@test "@validate: same-document \$ref resolves against \$defs" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","additionalProperties":{"$ref":"#/$defs/entry"},"$defs":{"entry":{"type":"object","required":["version"],"properties":{"version":{"type":"string"}}}}}
SCHEMA

  run @validate '{"jq":{"version":"1.7"}}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"jq":{"crate":"jq"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.jq: missing required field 'version'"
  __validate_teardown
}

@test "@validate: \$ref into a nested pointer resolves" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"x":{"$ref":"#/$defs/outer/inner"}},"$defs":{"outer":{"inner":{"type":"number"}}}}
SCHEMA

  run @validate '{"x":7}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":"seven"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.x: expected number, got string'
  __validate_teardown
}

@test "@validate: \$ref alongside sibling keywords enforces both" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"properties":{"x":{"$ref":"#/$defs/word","maxLength":3}},"$defs":{"word":{"type":"string"}}}
SCHEMA

  run @validate '{"x":"abc"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":"abcd"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'exceeds maxLength 3'

  run @validate '{"x":42}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'expected string, got number'
  __validate_teardown
}

@test "@validate: unresolvable \$ref is a validation error" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"x":{"$ref":"other.schema.json#/$defs/x"}}}
SCHEMA

  run @validate '{"x":{"anything":true}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "unresolvable \$ref 'other.schema.json#/\$defs/x'"
  __validate_teardown
}

@test "@validate: \$ref to a missing \$defs pointer is a validation error" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"x":{"$ref":"#/$defs/nope"}},"$defs":{}}
SCHEMA

  run @validate '{"x":1}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not resolve to a schema"
  __validate_teardown
}

@test "@validate: cross-document \$ref resolves against a sibling file" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"x":{"$ref":"defs.schema.json#/$defs/entry"}}}
SCHEMA
  cat > "$SCHEMA_DIR/defs.schema.json" <<'SCHEMA'
{"$defs":{"entry":{"type":"object","required":["version"],"properties":{"version":{"type":"string"}}}}}
SCHEMA

  run @validate '{"x":{"version":"1.0"}}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":{"crate":"jq"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.x: missing required field 'version'"
  __validate_teardown
}

@test "@validate: cross-document \$ref without a fragment uses the whole document" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"x":{"$ref":"entry.schema.json"}}}
SCHEMA
  cat > "$SCHEMA_DIR/entry.schema.json" <<'SCHEMA'
{"type":"string","minLength":2}
SCHEMA

  run @validate '{"x":"ok"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":"a"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'below minLength 2'
  __validate_teardown
}

@test "@validate: nested cross-document \$refs resolve relative to each document" {
  __validate_setup
  mkdir -p "$SCHEMA_DIR/sub"
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"t":{"$ref":"sub/b.schema.json#/$defs/thing"}}}
SCHEMA
  cat > "$SCHEMA_DIR/sub/b.schema.json" <<'SCHEMA'
{"$defs":{"thing":{"type":"object","properties":{"s":{"$ref":"../shared.schema.json#/$defs/short"}}}}}
SCHEMA
  cat > "$SCHEMA_DIR/shared.schema.json" <<'SCHEMA'
{"$defs":{"short":{"type":"string","maxLength":3}}}
SCHEMA

  run @validate '{"t":{"s":"ab"}}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"t":{"s":"abcdef"}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.t.s: string length 6 exceeds maxLength 3'
  __validate_teardown
}

@test "@validate: \$ref by declared \$id resolves a loaded document" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"a":{"$ref":"shared.schema.json#/$defs/short"},"b":{"$ref":"urn:shared#/$defs/short"}}}
SCHEMA
  cat > "$SCHEMA_DIR/shared.schema.json" <<'SCHEMA'
{"$id":"urn:shared","$defs":{"short":{"type":"string","maxLength":3}}}
SCHEMA

  run @validate '{"a":"ab","b":"cd"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"a":"ab","b":"cdef"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.b: string length 4 exceeds maxLength 3'
  __validate_teardown
}

@test "@validate: self-referencing \$ref reports a circular error instead of hanging" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"$ref":"#"}
SCHEMA

  run @validate '5' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "circular \$ref '#'"
  __validate_teardown
}

@test "@validate: mutually recursive \$refs report a circular error instead of hanging" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"$ref":"#/$defs/a","$defs":{"a":{"$ref":"#/$defs/b"},"b":{"$ref":"#/$defs/a"}}}
SCHEMA

  run @validate '5' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "circular \$ref"
  __validate_teardown
}

@test "@validate: recursive schema over nested data terminates and validates" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"$ref":"#/$defs/node","$defs":{"node":{"type":"object","required":["name"],"properties":{"name":{"type":"string"},"children":{"type":"array","items":{"$ref":"#/$defs/node"}}}}}}
SCHEMA

  run @validate '{"name":"root","children":[{"name":"leaf"},{"name":"mid","children":[{"name":"deep"}]}]}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"name":"root","children":[{"name":"mid","children":[{"nope":true}]}]}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "missing required field 'name'"
  __validate_teardown
}

@test "@validate: boolean subschemas are honored" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"open":{"$ref":"#/$defs/anything"},"closed":{"$ref":"#/$defs/nothing"}},"$defs":{"anything":true,"nothing":false}}
SCHEMA

  run @validate '{"open":[1,2,3]}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"closed":1}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "disallowed by 'false' schema"
  __validate_teardown
}

@test "@validate: \$ref must be a string" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"properties":{"x":{"$ref":["#/$defs/a"]}},"$defs":{"a":{"type":"number"}}}
SCHEMA

  run @validate '{"x":1}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "\$ref must be a string"
  __validate_teardown
}

@test "@validate: \$ref pointer unescapes ~1 (slash) and ~0 (tilde) tokens" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"properties":{"x":{"$ref":"#/$defs/a~1b~0c"}},"$defs":{"a/b~c":{"type":"number"}}}
SCHEMA

  run @validate '{"x":1}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":"no"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.x: expected number, got string'
  __validate_teardown
}

@test "@validate: \$ref into an array-index pointer resolves" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"properties":{"x":{"$ref":"#/$defs/choices/1"}},"$defs":{"choices":[{"type":"string"},{"type":"number"}]}}
SCHEMA

  run @validate '{"x":7}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":"seven"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.x: expected number, got string'
  __validate_teardown
}

@test "@validate: chained \$refs (ref to a ref) resolve to the final schema" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"properties":{"x":{"$ref":"#/$defs/a"}},"$defs":{"a":{"$ref":"#/$defs/b"},"b":{"type":"boolean"}}}
SCHEMA

  run @validate '{"x":true}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"x":"nope"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.x: expected boolean, got string'
  __validate_teardown
}

@test "@validate: \$ref to a non-schema node is a validation error" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"title":"Doc","properties":{"x":{"$ref":"#/title"}}}
SCHEMA

  run @validate '{"x":1}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not resolve to a schema"
  __validate_teardown
}

@test "@validate: \$ref drives additionalProperties and items subschemas" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"tags":{"type":"array","items":{"$ref":"#/$defs/tag"}}},"additionalProperties":{"$ref":"#/$defs/tag"},"$defs":{"tag":{"type":"string","minLength":2}}}
SCHEMA

  run @validate '{"tags":["ok","fine"],"extra":"yes"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"tags":["ok","x"]}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.tags[1]: string length 1 is below minLength 2'

  run @validate '{"extra":"x"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.extra: string length 1 is below minLength 2'
  __validate_teardown
}

@test "@validate: anyOf branch containing a \$ref matches" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"anyOf":[{"$ref":"#/$defs/num"},{"type":"string"}],"$defs":{"num":{"type":"number"}}}
SCHEMA

  run @validate '42' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate 'true' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not match any of anyOf"
  __validate_teardown
}

@test "@validate: multiple \$refs into one external document load it once and both enforce" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"a":{"$ref":"defs.schema.json#/$defs/short"},"b":{"$ref":"defs.schema.json#/$defs/long"}}}
SCHEMA
  cat > "$SCHEMA_DIR/defs.schema.json" <<'SCHEMA'
{"$defs":{"short":{"type":"string","maxLength":2},"long":{"type":"string","minLength":4}}}
SCHEMA

  run @validate '{"a":"ab","b":"abcd"}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"a":"abc","b":"ab"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial '$.a: string length 3 exceeds maxLength 2'
  __validate_teardown
}

@test "@validate: transitive cross-document cycle terminates with a circular error" {
  __validate_setup
  cat > "$SCHEMA_DIR/a.schema.json" <<'SCHEMA'
{"$ref":"b.schema.json#/$defs/start"}
SCHEMA
  cat > "$SCHEMA_DIR/b.schema.json" <<'SCHEMA'
{"$defs":{"start":{"$ref":"a.schema.json"}}}
SCHEMA

  run @validate '5' "$SCHEMA_DIR/a.schema.json"
  assert_failure
  assert_output --partial "circular \$ref"
  __validate_teardown
}

@test "@validate: cross-document \$ref to a missing pointer is a validation error" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"properties":{"x":{"$ref":"defs.schema.json#/$defs/absent"}}}
SCHEMA
  cat > "$SCHEMA_DIR/defs.schema.json" <<'SCHEMA'
{"$defs":{"present":{"type":"number"}}}
SCHEMA

  run @validate '{"x":1}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not resolve to a schema"
  __validate_teardown
}

@test "@validate: recursive cross-file schema validates a deeply nested error path" {
  __validate_setup
  mkdir -p "$SCHEMA_DIR/nodes"
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"$ref":"nodes/node.schema.json"}
SCHEMA
  cat > "$SCHEMA_DIR/nodes/node.schema.json" <<'SCHEMA'
{"type":"object","required":["name"],"properties":{"name":{"type":"string"},"child":{"$ref":"node.schema.json"}}}
SCHEMA

  run @validate '{"name":"a","child":{"name":"b","child":{"name":"c"}}}' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '{"name":"a","child":{"name":"b","child":{"child":{}}}}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "$.child.child: missing required field 'name'"
  __validate_teardown
}

@test "@validate: allOf requires every subschema" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"allOf":[{"type":"number"},{"minimum":10}]}
SCHEMA

  run @validate '15' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '5' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "is below minimum 10"
  __validate_teardown
}

@test "@validate: anyOf requires at least one subschema" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"anyOf":[{"type":"number"},{"type":"string"}]}
SCHEMA

  run @validate '"ok"' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate 'true' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "does not match any of anyOf"
  __validate_teardown
}

@test "@validate: oneOf requires exactly one subschema" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"oneOf":[{"type":"number","minimum":0},{"type":"number","maximum":5}]}
SCHEMA

  run @validate '10' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '3' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "matches 2 of oneOf, expected exactly 1"
  __validate_teardown
}

@test "@validate: not rejects values matching the subschema" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"not":{"type":"string"}}
SCHEMA

  run @validate '42' "$SCHEMA_DIR/s.json"
  assert_success

  run @validate '"nope"' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "must not match the 'not' schema"
  __validate_teardown
}

@test "@validate: ops.lock schema enforces nested toolEntry shape" {
  run @validate '{"system":{"jq":{"version":"1.7"}}}' "$SHELLOPS_DIR/schema/shellops.schema.json"
  assert_success

  run @validate '{"cargo-install":{"ripgrep":{"crate":"ripgrep"}}}' "$SHELLOPS_DIR/schema/shellops.schema.json"
  assert_failure
  assert_output --partial "missing required field 'version'"
}

@test "@validate: manifest schema enforces semver pattern" {
  run @validate '{"name":"n","description":"d","org":"o","repo":"r","latest":"not-semver","stable":"1.2.0","naming":{"major":"M","minor":"m"}}' "$SHELLOPS_DIR/schema/manifest.schema.json"
  assert_failure
  assert_output --partial "does not match pattern"
}

# --------------------------------------------------------------------------
# gap coverage: keywords / edge cases not covered above
# --------------------------------------------------------------------------

@test "@validate: minItems passes with enough elements" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","minItems":2}
SCHEMA
  run @validate '[1,2]' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: minItems fails with too few elements" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"array","minItems":3}
SCHEMA
  run @validate '[1]' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'minimum is 3'
  __validate_teardown
}

@test "@validate: additionalProperties false respects patternProperties" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"object","properties":{"id":{"type":"number"}},"patternProperties":{"^x_":{"type":"string"}},"additionalProperties":false}
SCHEMA
  run @validate '{"id":1,"x_tag":"ok"}' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '{"id":1,"x_tag":"ok","rogue":true}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial "unexpected property 'rogue'"
  __validate_teardown
}

@test "@validate: string keywords are skipped for non-string values" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"minLength":10,"maxLength":20,"pattern":"^x$"}
SCHEMA
  run @validate '42' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: numeric keywords are skipped for non-number values" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"minimum":0,"maximum":100,"multipleOf":5}
SCHEMA
  run @validate '"hello"' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: combined string constraints" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"string","minLength":2,"maxLength":5,"pattern":"^[a-z]+$"}
SCHEMA
  run @validate '"abc"' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '"a"' "$SCHEMA_DIR/s.json"
  assert_failure
  run @validate '"abcdef"' "$SCHEMA_DIR/s.json"
  assert_failure
  run @validate '"AB"' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: combined numeric constraints" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","minimum":0,"maximum":100,"multipleOf":5}
SCHEMA
  run @validate '50' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '7' "$SCHEMA_DIR/s.json"
  assert_failure
  run @validate '105' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: empty schema accepts any value" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{}
SCHEMA
  run @validate '{}' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '"anything"' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '42' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: boolean type" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"boolean"}
SCHEMA
  run @validate 'true' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate 'false' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '1' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: null type" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"null"}
SCHEMA
  run @validate 'null' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '""' "$SCHEMA_DIR/s.json"
  assert_failure
  __validate_teardown
}

@test "@validate: \$ref at document root delegates to \$defs" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"$ref":"#/$defs/entry","$defs":{"entry":{"type":"object","required":["id"],"properties":{"id":{"type":"number"}}}}}
SCHEMA
  run @validate '{"id":1}' "$SCHEMA_DIR/s.json"
  assert_success
  run @validate '{"id":"bad"}' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'expected number, got string'
  __validate_teardown
}

@test "@validate: oneOf fails when no subschema matches" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"oneOf":[{"type":"string"},{"type":"number"}]}
SCHEMA
  run @validate 'true' "$SCHEMA_DIR/s.json"
  assert_failure
  assert_output --partial 'matches 0 of oneOf'
  __validate_teardown
}

@test "@validate: exclusiveMaximum passes below the boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","exclusiveMaximum":10}
SCHEMA
  run @validate '9' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

@test "@validate: exclusiveMinimum passes above the boundary" {
  __validate_setup
  cat > "$SCHEMA_DIR/s.json" <<'SCHEMA'
{"type":"number","exclusiveMinimum":0}
SCHEMA
  run @validate '1' "$SCHEMA_DIR/s.json"
  assert_success
  __validate_teardown
}

# ==========================================================================
# @jq
# ==========================================================================

@test "@jq: runs a .jq file against input" {
  local script_file
  script_file="$(mktemp --suffix=.jq)"
  echo '[.items[] | .name]' > "$script_file"

  run @jq "$script_file" '{"items":[{"name":"a"},{"name":"b"}]}'
  assert_success
  assert_output '["a","b"]'
  rm -f "$script_file"
}

@test "@jq: passes extra args through to jq" {
  local script_file
  script_file="$(mktemp --suffix=.jq)"
  # shellcheck disable=SC2016
  echo '{result: .value, label: $lbl}' > "$script_file"

  run @jq "$script_file" '{"value":42}' --arg lbl "hello"
  assert_success
  assert_output '{"result":42,"label":"hello"}'
  rm -f "$script_file"
}
