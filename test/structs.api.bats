#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns the variable named first, which shellcheck reads as a change local to the test

setup() {
  load helpers/json_setup.bash
  load helpers/exec_stub.bash
}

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

@test "@get: reads a simple field" {
  run printing @get '{"name":"alice"}' '.name'
  assert_output "alice"
}

@test "@get: reads a nested field" {
  run printing @get '{"user":{"id":42}}' '.user.id'
  assert_output "42"
}

@test "@get: returns default when field is missing" {
  run printing @get '{}' '.name' "fallback"
  assert_output "fallback"
}

@test "@get: returns default when field is null" {
  run printing @get '{"name":null}' '.name' "fallback"
  assert_output "fallback"
}

@test "@get: returns default when the document is empty" {
  run printing @get '' '.name' "fallback"
  assert_output "fallback"
}

@test "@get: returns null string when field is missing and no default" {
  run printing @get '{}' '.name'
  assert_output "null"
}

@test "@get: dynamic bare key" {
  run printing @get '{"My Header":"value"}' "My Header"
  assert_output "value"
}

@test "@get: array index" {
  run printing @get '["a","b","c"]' '.[1]'
  assert_output "b"
}

@test "@get: default with special characters" {
  run printing @get '{}' '.x' 'hello "world"'
  assert_output 'hello "world"'
}

@test "@get: variadic tries first path" {
  local json='{"nodes":[1,2],"edges":[3,4]}'
  local result
  @get result "$json" '.nodes' '.edges' '[]'
  assert_equal "$(jq -c '.' <<< "$result")" '[1,2]'
}

@test "@get: variadic falls through to second path" {
  local json='{"edges":[3,4]}'
  local result
  @get result "$json" '.nodes' '.edges' '[]'
  assert_equal "$(jq -c '.' <<< "$result")" '[3,4]'
}

@test "@get: variadic falls through null to second path" {
  local json='{"nodes":null,"edges":[3,4]}'
  local result
  @get result "$json" '.nodes' '.edges' '[]'
  assert_equal "$(jq -c '.' <<< "$result")" '[3,4]'
}

@test "@get: variadic falls through to default when all paths miss" {
  run printing @get '{}' '.nodes' '.edges' '[]'
  assert_struct '[]'
}

@test "@get: variadic with string values" {
  local json='{"alias":"bob"}'
  run printing @get "$json" '.preferred_name' '.alias' '.id' 'unknown'
  assert_output 'bob'
}

@test "@get: variadic returns default when all paths are null" {
  local json='{"a":null,"b":null}'
  run printing @get "$json" '.a' '.b' 'fallback'
  assert_output 'fallback'
}

@test "@get: variadic with two args is unchanged (no default)" {
  run printing @get '{"x":42}' '.x'
  assert_output '42'
}

@test "@get: variadic keeps false at the first path, since false is a value" {
  run printing @get '{"a":false,"b":1}' '.a' '.b' 'd'
  assert_output 'false'
}

@test "@get: variadic keeps zero at the first path" {
  run printing @get '{"a":0,"b":1}' '.a' '.b' 'd'
  assert_output '0'
}

@test "@get: variadic falls through an empty string" {
  run printing @get '{"a":"","b":"x"}' '.a' '.b' 'd'
  assert_output 'x'
}

@test "@get: variadic falls through a path that does not apply to the value" {
  run printing @get '{"a":"str","b":2}' '.a.b' '.b' 'd'
  assert_output '2'
}

@test "@get: variadic with bare keys and a quoted default" {
  run printing @get '{"My Header":"v"}' 'nope' 'My Header' 'hello "world"'
  assert_output 'v'
}

@test "@get: variadic with three args is backwards compatible" {
  run printing @get '{}' '.name' 'default_name'
  assert_output 'default_name'
}

@test "@unwrap: decodes JSON string to raw text" {
  run printing @unwrap '"my-repo"'
  assert_output 'my-repo'
}

@test "@unwrap: decodes number" {
  run printing @unwrap '42'
  assert_output '42'
}

@test "@unwrap: matches @get root" {
  local s='quotes "inside"'
  @wrap wrapped "$s"
  run printing @unwrap "$wrapped"
  assert_output "$s"
}

@test "@unwrap: default prints a structured value as a struct" {
  run printing @unwrap '{"k":1}'
  assert_success
  assert_struct '{"k":1}'
}

@test "@unwrap: compact option emits single-line JSON for objects" {
  @obj at1 '.compact' true
  run printing @unwrap '{ "k": 1 }' "$at1"
  assert_success
  assert_struct '{"k":1}'
}

@test "@unwrap: compact option emits single-line JSON for arrays" {
  @obj at2 '.compact' true
  run printing @unwrap '[1, 2, 3]' "$at2"
  assert_success
  assert_struct '[1,2,3]'
}

@test "@unwrap: compact option still emits strings verbatim" {
  @obj at3 '.compact' true
  run printing @unwrap '"hello world"' "$at3"
  assert_success
  assert_output 'hello world'
}

@test "@unwrap: compact option leaves scalars unchanged" {
  @obj at4 '.compact' true
  run printing @unwrap 'null' "$at4"
  assert_success
  assert_output 'null'
}

@test "@wrap: matches @encode_string output" {
  local raw=$'line\nsecond "q"'
  @wrap at5 "$raw"
  @encode_string at6 "$raw"
  assert_equal "$at5" "$at6"
}

@test "@compact: minifies JSON object" {
  run printing @compact $'{\n  "a": 1\n}'
  assert_success
  assert_struct '{"a":1}'
}

@test "@set: single key-value pair" {
  run printing @set '{}' '.name' "alice"
  assert_success
  @get at7 "$output" '.name'
  assert_equal "$at7" "alice"
}

@test "@set: multiple key-value pairs (variadic)" {
  run printing @set '{}' '.name' "alice" '.age' '25'
  assert_success
  @get at8 "$output" '.name'
  assert_equal "$at8" "alice"
  @get at9 "$output" '.age'
  assert_equal "$at9" "25"
}

@test "@set: overwrites existing scalar field" {
  run printing @set '{"name":"alice"}' '.name' "bob"
  assert_success
  @get at10 "$output" '.name'
  assert_equal "$at10" "bob"
}

@test "@set: overwrites null field" {
  run printing @set '{"name":null}' '.name' "bob"
  assert_success
  @get at11 "$output" '.name'
  assert_equal "$at11" "bob"
}

@test "@set: sets JSON object as value" {
  run printing @set '{}' '.meta' '{"version":1}'
  assert_success
  @get at12 "$output" '.meta.version'
  assert_equal "$at12" "1"
}

@test "@set: sets JSON array as value" {
  run printing @set '{}' '.tags' '["a","b"]'
  assert_success
  assert_equal "$(jq -c '.tags' <<< "$output")" '["a","b"]'
}

@test "@set: dynamic bare key" {
  run printing @set '{}' "Impact" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
}

@test "@set: multiple dynamic bare keys (variadic)" {
  run printing @set '{}' "Impact" '[]' "Quality" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
  assert_equal "$(jq -c '.Quality' <<< "$output")" '[]'
}

@test "@set: type guard rejects setting field on string" {
  run printing @set '"hello"' '.name' "fail"
  assert_failure
}

@test "@set: type guard rejects setting field on number" {
  run printing @set '42' '.name' "fail"
  assert_failure
}

@test "@set: type guard rejects nested field on string parent" {
  run printing @set '{"foo":"hello"}' '.foo.bar' "fail"
  assert_failure
}

@test "@set: type guard rejects nested field on number parent" {
  run printing @set '{"foo":42}' '.foo.bar' "fail"
  assert_failure
}

@test "@set: nested field on object parent" {
  run printing @set '{"foo":{"existing":"value"}}' '.foo.bar' "baz"
  assert_success
  @get at13 "$output" '.foo.bar'
  assert_equal "$at13" "baz"
  @get at14 "$output" '.foo.existing'
  assert_equal "$at14" "value"
}

@test "@set: nested field on null parent" {
  run printing @set '{"foo":null}' '.foo.bar' "baz"
  assert_success
  @get at15 "$output" '.foo.bar'
  assert_equal "$at15" "baz"
}

@test "@set: sets on null json (creates object)" {
  run printing @set 'null' '.name' "alice"
  assert_success
  @get at16 "$output" '.name'
  assert_equal "$at16" "alice"
}

@test "@patch: a supplied value is written" {
  run printing @patch '{}' '.name' "alice"
  assert_success
  @get at17 "$output" '.name'
  assert_equal "$at17" "alice"
}

@test "@patch: an omitted value is not written as empty" {
  run printing @patch '{}' '.name' ""
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{}'
}

@test "@patch: an omitted value leaves the field as it was" {
  run printing @patch '{"name":"alice"}' '.name' ""
  assert_success
  @get at18 "$output" '.name'
  assert_equal "$at18" "alice"
}

@test "@patch: each pair is judged on its own" {
  run printing @patch '{}' '.name' "alice" '.nick' "" '.age' '25'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"name":"alice","age":25}'
}

@test "@patch: no pairs at all is the struct unchanged" {
  run printing @patch '{"name":"alice"}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"name":"alice"}'
}

@test "@patch: a JSON value is set as JSON, not as a string" {
  run printing @patch '{}' '.tags' '["a","b"]'
  assert_success
  assert_equal "$(jq -c '.tags' <<< "$output")" '["a","b"]'
}

@test "@patch: it inherits @set's type guard" {
  run printing @patch '"hello"' '.name' "fail"
  assert_failure
}

@test "@push: 2-arg appends to root array" {
  run printing @push '[]' '"item"'
  assert_success
  assert_struct '["item"]'
}

@test "@push: 3-arg variadic appends multiple to root with explicit path" {
  run printing @push '[]' '.' '"a"' '"b"' '"c"'
  assert_success
  assert_struct '["a","b","c"]'
}

@test "@push: 3-arg appends at specified path" {
  local json='{"items":[]}'
  run printing @push "$json" '.items' '"x"'
  assert_success
  assert_struct '{"items":["x"]}'
}

@test "@push: 3-arg variadic appends multiple at path" {
  local json='{"items":[]}'
  run printing @push "$json" '.items' '"x"' '"y"'
  assert_success
  assert_struct '{"items":["x","y"]}'
}

@test "@push: appends JSON objects via explicit root path" {
  run printing @push '[]' '.' '{"id":1}' '{"id":2}'
  assert_success
  assert_struct '[{"id":1},{"id":2}]'
}

@test "@push: preserves existing elements" {
  run printing @push '["existing"]' '"new"'
  assert_success
  assert_struct '["existing","new"]'
}

@test "@push: prints the whole document with the element in place" {
  run printing @push '{"items":[]}' '.items' '{"id":1}'
  assert_success
  assert_struct '{"items":[{"id":1}]}'
}

@test "@push: type guard rejects push on object" {
  run printing @push '{}' '"item"'
  assert_failure
}

@test "@push: type guard rejects push on string" {
  run printing @push '"hello"' '"item"'
  assert_failure
}

@test "@push: 3-arg type guard rejects push on non-array path" {
  run printing @push '{"x":"string"}' '.x' '"item"'
  assert_failure
}

@test "@push: dynamic bare key path" {
  local json='{"My List":[]}'
  run printing @push "$json" "My List" '"val"'
  assert_success
  assert_struct '{"My List":["val"]}'
}

@test "@obj: no args yields an empty object" {
  run printing @obj
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{}'
}

@test "@obj: single key/value pair" {
  run printing @obj '.runner' "bats"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"runner":"bats"}'
}

@test "@arr: no args yields an empty array" {
  run printing @arr
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[]'
}

@test "@set: no pairs returns the input unchanged" {
  run printing @set '{"a":1}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1}'
}

@test "@arr: single element" {
  run printing @arr "alpha"
  assert_success
  assert_struct '["alpha"]'
}

@test "@arr: multiple elements preserve order" {
  run printing @arr "alpha" "beta" "gamma"
  assert_success
  assert_struct '["alpha","beta","gamma"]'
}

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

@test "@empty: an empty array is empty" {
  run @empty '[]'
  assert_success
}

@test "@empty: an empty object is empty" {
  run @empty '{}'
  assert_success
}

@test "@empty: null, a scalar and a bare string are type errors, not empties" {
  run @empty 'null'
  assert_failure 2
  assert_output --partial "not a struct array or object"

  run @empty ''
  assert_failure 2

  run @empty '""'
  assert_failure 2

  run @empty '0'
  assert_failure 2
}

@test "@empty: an array with an element is not empty" {
  run @empty '[1]'
  assert_failure
}

@test "@empty: an object with a key is not empty" {
  run @empty '{"a":1}'
  assert_failure
}

@test "@len: array length" {
  run printing @len '[1,2,3]'
  assert_output "3"
}

@test "@len: empty array" {
  run printing @len '[]'
  assert_output "0"
}

@test "@len: object key count" {
  run printing @len '{"a":1,"b":2}'
  assert_output "2"
}

@test "@len: empty object" {
  run printing @len '{}'
  assert_output "0"
}

@test "@len: string length" {
  run printing @len '"hello"'
  assert_output "5"
}

@test "@dump: outputs formatted json" {
  local result
  @dump result '{"a":1}'
  assert_equal "$(jq -c '.' <<< "$result")" '{"a":1}'
}

@test "@dump: applies filter" {
  run printing @dump '{"a":1,"b":2}' '{a}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1}'
}

@test "@dump: default filter is identity" {
  run printing @dump '{"a":1,"b":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1,"b":2}'
}

double_value() {
  local elem="$1"
  echo $(( elem * 2 ))
}

add_offset() {
  local elem="$1" offset="$2"
  echo $(( elem + offset ))
}

extract_name() {
  @get __extract_name__out "$1" '.name'
  println "$__extract_name__out"
}

@test "@map: transforms each element" {
  run printing @map double_value '[1,2,3]'
  assert_success
  assert_struct '[2,4,6]'
}

@test "@map: forwards extra_args to callback" {
  run printing @map add_offset '[10,20,30]' "5"
  assert_success
  assert_struct '[15,25,35]'
}

@test "@map: empty array returns empty array" {
  run printing @map double_value '[]'
  assert_success
  assert_struct '[]'
}

@test "@map: works with object elements" {
  run printing @map extract_name '[{"name":"alice"},{"name":"bob"}]'
  assert_success
  assert_struct '["alice","bob"]'
}

element_with_index() {
  local elem="$1" idx="$2"
  echo "$(( elem + idx ))"
}

@test "@mapi: passes index to callback" {
  run printing @mapi element_with_index '[10,20,30]'
  assert_success
  assert_struct '[10,21,32]'
}

tag_with_position() {
  local elem="$1" idx="$2"
  @set __tag_with_position__out "$elem" '.position' "$idx"
  println "$__tag_with_position__out"
}

@test "@mapi: index and extra_args both forwarded" {
  run printing @mapi element_with_index '[100,200]'
  assert_success
  assert_struct '[100,201]'
}

tag_here() {
  @unwrap __tag_here__unwrap_19 "$1"
  printf '%s here\n' "$__tag_here__unwrap_19"
}

@test "@map: a callback's bare string joins the array as a string" {
  run printing @map tag_here '["ab","c"]'
  assert_success
  assert_struct '["ab here","c here"]'
}

pair_with_self() {
  @arr __pair_with_self__out "$1" "$1"
  println "$__pair_with_self__out"
}

@test "@map: a callback's nested array joins whole" {
  run printing @map pair_with_self '[1,2]'
  assert_success
  assert_struct '[[1,1],[2,2]]'
}

inner_object() {
  @get __inner_object__out "$1" '.o'
  println "$__inner_object__out"
}

@test "@map: a pretty-printed object from the callback joins as one element" {
  run printing @map inner_object '[{"o":{"a":1,"b":2}},{"o":{"c":[3]}}]'
  assert_success
  assert_struct '[{"a":1,"b":2},{"c":[3]}]'
}

empty_string() {
  printf ''
}

@test "@map: a callback's empty output joins as the empty string" {
  run printing @map empty_string '[1,2]'
  assert_success
  assert_struct '["",""]'
}

sum_reducer() {
  local acc="$1" elem="$2"
  echo $(( acc + elem ))
}

sum_with_multiplier() {
  local acc="$1" elem="$2" multiplier="$3"
  echo $(( acc + elem * multiplier ))
}

@test "@reduce: accumulates values" {
  run printing @reduce sum_reducer '[1,2,3,4]' "0"
  assert_success
  assert_output "10"
}

@test "@reduce: forwards extra_args" {
  run printing @reduce sum_with_multiplier '[1,2,3]' "0" "10"
  assert_success
  assert_output "60"
}

@test "@reduce: empty array returns initial accumulator" {
  run printing @reduce sum_reducer '[]' "99"
  assert_success
  assert_output "99"
}

collect_keys() {
  local acc="$1" elem="$2"
  local key
  @get key "$elem" '.k'
  @push __collect_keys__out "$acc" "\"$key\""
  println "$__collect_keys__out"
}

@test "@reduce: builds up a JSON array accumulator" {
  run printing @reduce collect_keys '[{"k":"a"},{"k":"b"}]' '[]'
  assert_success
  assert_struct '["a","b"]'
}

@test "@reduce: omitted accumulator seeds an empty array" {
  run printing @reduce collect_keys '[{"k":"a"},{"k":"b"}]'
  assert_success
  assert_struct '["a","b"]'
}

indexed_sum() {
  local acc="$1" elem="$2" idx="$3"
  echo $(( acc + elem * idx ))
}

@test "@reducei: passes index to callback" {
  run printing @reducei indexed_sum '[10,10,10]' "0"
  assert_success
  # 10*0 + 10*1 + 10*2 = 0 + 10 + 20 = 30
  assert_output "30"
}

collect_indexed_keys() {
  local acc="$1" elem="$2" idx="$3"
  local key
  @get key "$elem" '.k'
  @push __collect_indexed_keys__out "$acc" "\"$idx:$key\""
  println "$__collect_indexed_keys__out"
}

@test "@reducei: omitted accumulator seeds an empty array" {
  run printing @reducei collect_indexed_keys '[{"k":"a"},{"k":"b"}]'
  assert_success
  assert_struct '["0:a","1:b"]'
}

print_argv() {
  printf '%d\n' "$#"
  printf '%s\n' "$@"
}

@test "@apply: runs the command with the elements as its last arguments" {
  run @apply print_argv --fixed '["a.toml","b.toml"]'
  assert_success
  assert_line --index 0 '3'
  assert_line --index 1 '--fixed'
  assert_line --index 2 'a.toml'
  assert_line --index 3 'b.toml'
}

@test "@apply: an empty array runs the bare command" {
  run @apply print_argv '[]'
  assert_success
  assert_output '0'
}

@test "@apply: an element with spaces stays one argument" {
  run @apply print_argv '["two words"]'
  assert_success
  assert_line --index 0 '1'
  assert_line --index 1 'two words'
}

@test "@apply: the command's own status comes back" {
  run @apply test -f '["ignored"]'
  assert_failure
}

@test "@println: prints each element as its own line" {
  run @println '["ready","two words",3,true]'
  assert_success
  assert_line --index 0 'ready'
  assert_line --index 1 'two words'
  assert_line --index 2 '3'
  assert_line --index 3 'true'
  [ "${#lines[@]}" -eq 4 ]
}

@test "@println: an empty array prints nothing" {
  run @println '[]'
  assert_success
  assert_output ''
}

echo_element() {
  local elem="$1"
  echo "visited:$elem"
}

# The callback above, printing a structured element as its JSON.
echo_json_element() {
  echo "visited:$(json_of "$1")"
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
  run @foreach echo_json_element '[null,0,false,{"k":1}]'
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

is_even() {
  local n="$1"
  (( n % 2 == 0 ))
}

is_named() {
  local elem="$1" target="$2"
  local name
  @get name "$elem" '.name'
  [[ "$name" == "$target" ]]
}

@test "@find: returns first matching element" {
  run printing @find is_even '[1,3,4,6]'
  assert_success
  assert_output "4"
}

@test "@find: returns null when nothing matches" {
  run printing @find is_even '[1,3,5]'
  assert_success
  assert_output "null"
}

@test "@find: forwards extra_args" {
  local arr='[{"name":"alice"},{"name":"bob"},{"name":"carol"}]'
  run printing @find is_named "$arr" "bob"
  assert_success
  @get at20 "$output" '.name'
  assert_equal "$at20" "bob"
}

@test "@find: empty array returns null" {
  run printing @find is_even '[]'
  assert_success
  assert_output "null"
}

@test "@any: true when one element matches, false when none does" {
  @any at21 is_even '[1,3,4]'
  assert_equal "$at21" true
  @any at22 is_even '[1,3,5]'
  assert_equal "$at22" false
}

@test "@any: forwards extra_args, and an empty array answers false" {
  local arr='[{"name":"alice"},{"name":"bob"}]'
  @any at23 is_named "$arr" "bob"
  assert_equal "$at23" true
  @any at24 is_named "$arr" "carol"
  assert_equal "$at24" false
  @any at25 is_even '[]'
  assert_equal "$at25" false
}

@test "@all: true only when every element matches" {
  @all at26 is_even '[2,4,6]'
  assert_equal "$at26" true
  @all at27 is_even '[2,3,6]'
  assert_equal "$at27" false
}

@test "@all: forwards extra_args, and an empty array answers true" {
  local arr='[{"name":"bob"},{"name":"bob"}]'
  @all at28 is_named "$arr" "bob"
  assert_equal "$at28" true
  @all at29 is_named "$arr" "alice"
  assert_equal "$at29" false
  @all at30 is_even '[]'
  assert_equal "$at30" true
}

is_at_even_index() {
  local _elem="$1" idx="$2"
  (( idx % 2 == 0 ))
}

@test "@findi: passes index to callback" {
  run printing @findi is_at_even_index '["a","b","c"]'
  assert_success
  # index 0 is even, so "a" is returned
  assert_output '"a"'
}

# The nested-iteration callbacks below exercise the verbs whose callbacks run
# in the caller's shell: they have to survive a callback that calls the same
# verb again, because the inner loop owns the same globals as the outer one.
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
  @find __find_even_after_searching__out is_even '[7,9]'
  is_even "$elem"
}

@test "@find: a callback that searches in turn still returns the outer match" {
  run printing @find find_even_after_searching '[1,3,4,6]'
  assert_success
  assert_output "4"
}

@test "@find: a callback that searches in turn still returns null when nothing matches" {
  run printing @find find_even_after_searching '[1,3,5]'
  assert_success
  assert_output "null"
}

findi_at_index_two() {
  local _elem="$1" idx="$2"
  @findi __findi_at_index_two__out is_at_even_index '["x","y"]'
  (( idx == 2 ))
}

@test "@findi: a callback that searches in turn still returns the outer match" {
  run printing @findi findi_at_index_two '["a","b","c"]'
  assert_success
  assert_output '"c"'
}

@test "@findi: a callback that searches in turn still returns null when nothing matches" {
  run printing @findi findi_at_index_two '["a","b"]'
  assert_success
  assert_output "null"
}

@test "@pluck: extracts simple field" {
  local arr='[{"name":"alice","age":30},{"name":"bob","age":25}]'
  run printing @pluck "$arr" '.name'
  assert_success
  assert_struct '["alice","bob"]'
}

@test "@pluck: extracts nested field" {
  local arr='[{"user":{"id":1}},{"user":{"id":2}}]'
  run printing @pluck "$arr" '.user.id'
  assert_success
  assert_struct '[1,2]'
}

@test "@pluck: dynamic bare key" {
  local arr='[{"My Key":"x"},{"My Key":"y"}]'
  run printing @pluck "$arr" "My Key"
  assert_success
  assert_struct '["x","y"]'
}

@test "@pluck: extracts object values" {
  local arr='[{"meta":{"a":1}},{"meta":{"b":2}}]'
  run printing @pluck "$arr" '.meta'
  assert_success
  assert_struct '[{"a":1},{"b":2}]'
}

@test "@pluck: extracts array values" {
  local arr='[{"tags":["x","y"]},{"tags":["z"]}]'
  run printing @pluck "$arr" '.tags'
  assert_success
  assert_struct '[["x","y"],["z"]]'
}

@test "@pluck: yields null for elements missing the path" {
  local arr='[{"name":"alice"},{"age":30},{"name":"bob"}]'
  run printing @pluck "$arr" '.name'
  assert_success
  assert_struct '["alice",null,"bob"]'
}

@test "@pluck: empty array returns empty" {
  run printing @pluck '[]' '.name'
  assert_success
  assert_struct '[]'
}

@test "@project: picks named fields from each element" {
  local input='[{"name":"a","color":"red","extra":1},{"name":"b","color":"blue","extra":2}]'
  run printing @project "$input" '{name, color}'
  assert_success
  assert_struct '[{"name":"a","color":"red"},{"name":"b","color":"blue"}]'
}

@test "@project: supports field renaming" {
  local input='[{"name":"a","color":"red"}]'
  run printing @project "$input" '{label: .name, hex: .color}'
  assert_success
  assert_struct '[{"label":"a","hex":"red"}]'
}

@test "@project: empty array returns empty array" {
  run printing @project '[]' '{name, color}'
  assert_success
  assert_struct '[]'
}

@test "@project: rejects bare path" {
  run printing @project '[{"name":"a"}]' '.name'
  assert_failure
}

@test "@project: rejects empty constructor" {
  run printing @project '[{"name":"a"}]' '{}'
  assert_failure
}

@test "@project: rejects raw jq filter" {
  run printing @project '[{"name":"a","score":1}]' 'map(.score)'
  assert_failure
}

@test "@project: type guard rejects object" {
  run printing @project '{"a":1}' '{a}'
  assert_failure
}

@test "@project: type guard rejects string" {
  run printing @project '"hello"' '{name}'
  assert_failure
}

@test "@sum: sums numeric array" {
  run printing @sum '[1,2,3,4]'
  assert_success
  assert_output "10"
}

@test "@sum: empty array returns 0" {
  run printing @sum '[]'
  assert_success
  assert_output "0"
}

@test "@sum: single element" {
  run printing @sum '[42]'
  assert_success
  assert_output "42"
}

@test "@sum: handles floats" {
  run printing @sum '[1.5,2.5]'
  assert_success
  assert_output "4"
}

@test "@sum: non-integral totals keep full precision" {
  run printing @sum '[10000000.5,1]'
  assert_success
  assert_output "10000001.5"
}

@test "@sum: array with nulls" {
  run printing @sum '[1,null,3]'
  assert_success
  assert_output "4"
}

@test "@sum: type guard rejects object" {
  run printing @sum '{"a":1}'
  assert_failure
}

@test "@sum: type guard rejects string" {
  run printing @sum '"hello"'
  assert_failure
}

@test "@sum: type guard rejects number" {
  run printing @sum '42'
  assert_failure
}

@test "@filter: keeps matching elements" {
  run printing @filter '[1,2,3,4,5]' '. > 3'
  assert_success
  assert_struct '[4,5]'
}

@test "@filter: no matches returns empty" {
  run printing @filter '[1,2,3]' '. > 10'
  assert_success
  assert_struct '[]'
}

@test "@filter: filters objects by field" {
  local arr='[{"active":true,"n":"a"},{"active":false,"n":"b"},{"active":true,"n":"c"}]'
  run printing @filter "$arr" '.active'
  assert_success
  local names
  @pluck names "$output" '.n'
  assert_equal "$(json_of "$names")" '["a","c"]'
}

@test "@filter: empty array returns empty" {
  run printing @filter '[]' '. > 0'
  assert_success
  assert_struct '[]'
}

@test "@intersect: returns common elements" {
  local a='["a","b","c"]'
  local b='["b","c","d"]'
  run printing @intersect "$a" "$b"
  assert_success
  assert_struct '["b","c"]'
}

@test "@intersect: no overlap returns empty" {
  local a='["a","b"]'
  local b='["c","d"]'
  run printing @intersect "$a" "$b"
  assert_success
  assert_struct '[]'
}

@test "@intersect: empty first array returns empty" {
  local b='["a","b"]'
  run printing @intersect '[]' "$b"
  assert_success
  assert_struct '[]'
}

@test "@intersect: empty second array returns empty" {
  local a='["a","b"]'
  run printing @intersect "$a" '[]'
  assert_success
  assert_struct '[]'
}

@test "@intersect: identical arrays return all" {
  local a='["x","y"]'
  local b='["x","y"]'
  run printing @intersect "$a" "$b"
  assert_success
  assert_struct '["x","y"]'
}

@test "@difference: returns elements only in first" {
  run printing @difference '["a","b","c"]' '["b"]'
  assert_success
  assert_struct '["a","c"]'
}

@test "@difference: disjoint arrays returns all of first" {
  run printing @difference '["a","b"]' '["c","d"]'
  assert_success
  assert_struct '["a","b"]'
}

@test "@difference: identical arrays returns empty" {
  run printing @difference '["a","b"]' '["a","b"]'
  assert_success
  assert_struct '[]'
}

@test "@difference: empty first returns empty" {
  run printing @difference '[]' '["a"]'
  assert_success
  assert_struct '[]'
}

@test "@difference: empty second returns all of first" {
  run printing @difference '["a","b"]' '[]'
  assert_success
  assert_struct '["a","b"]'
}

@test "@concat: merges two arrays" {
  run printing @concat '["a","b"]' '["c","d"]'
  assert_success
  assert_struct '["a","b","c","d"]'
}

@test "@concat: empty first array" {
  run printing @concat '[]' '["c","d"]'
  assert_success
  assert_struct '["c","d"]'
}

@test "@concat: empty second array" {
  run printing @concat '["a","b"]' '[]'
  assert_success
  assert_struct '["a","b"]'
}

@test "@concat: both empty" {
  run printing @concat '[]' '[]'
  assert_success
  assert_struct '[]'
}

@test "@join: joins with separator" {
  run printing @join '["a","b","c"]' ", "
  assert_success
  assert_output "a, b, c"
}

@test "@join: joins with empty separator" {
  run printing @join '["x","y","z"]' ""
  assert_success
  assert_output "xyz"
}

@test "@join: applies template before joining" {
  run printing @join '["a","b"]' " " '"\(.)-tag"'
  assert_success
  assert_output "a-tag b-tag"
}

@test "@join: backtick template" {
  # shellcheck disable=SC2016
  run printing @join '["godot","parser"]' " " '"`\(.)`"'
  assert_success
  # shellcheck disable=SC2016
  assert_output '`godot` `parser`'
}

@test "@join: empty array returns empty string" {
  run printing @join '[]' ", "
  assert_success
  assert_output ""
}

@test "@join: single element has no separator" {
  run printing @join '["only"]' ", "
  assert_success
  assert_output "only"
}

@test "@split: converts newline-delimited text to JSON array" {
  local input=$'alpha\nbeta\ngamma'
  run printing @split "$input"
  assert_success
  assert_struct '["alpha","beta","gamma"]'
}

@test "@split: single line" {
  run printing @split "only"
  assert_success
  assert_struct '["only"]'
}

@test "@split: empty string returns empty array" {
  run printing @split ""
  assert_success
  assert_struct '[]'
}

@test "@split: strips trailing newline" {
  local input=$'a\nb\n'
  run printing @split "$input"
  assert_success
  assert_struct '["a","b"]'
}

@test "@split: skips blank lines" {
  local input=$'first\n\nsecond\n\nthird'
  run printing @split "$input"
  assert_success
  assert_struct '["first","second","third"]'
}

@test "@split: preserves spaces within lines" {
  local input=$'hello world\nfoo bar'
  run printing @split "$input"
  assert_success
  assert_struct '["hello world","foo bar"]'
}

@test "@split: round-trips with @join" {
  local input=$'v1.0.0\nv1.1.0\nv2.0.0'
  local array
  @split array "$input"
  run printing @join "$array" $'\n'
  assert_success
  assert_output "$input"
}

@test "@split: splits on comma delimiter" {
  run printing @split "a,b,c" ","
  assert_success
  assert_struct '["a","b","c"]'
}

@test "@split: splits on colon delimiter" {
  run printing @split "usr:bin:local" ":"
  assert_success
  assert_struct '["usr","bin","local"]'
}

@test "@split: splits on multi-char delimiter" {
  run printing @split "one::two::three" "::"
  assert_success
  assert_struct '["one","two","three"]'
}

@test "@split: custom delimiter with single element" {
  run printing @split "only" ","
  assert_success
  assert_struct '["only"]'
}

@test "@typeof: returns object for object" {
  run printing @typeof '{"a":1}'
  assert_success
  assert_output "object"
}

@test "@typeof: returns array for array" {
  run printing @typeof '[1,2,3]'
  assert_success
  assert_output "array"
}

@test "@typeof: returns string for string" {
  run printing @typeof '"hello"'
  assert_success
  assert_output "string"
}

@test "@typeof: returns number for number" {
  run printing @typeof '42'
  assert_success
  assert_output "number"
}

@test "@typeof: returns null for null" {
  run printing @typeof 'null'
  assert_success
  assert_output "null"
}

@test "@typeof: returns boolean for boolean" {
  run printing @typeof 'true'
  assert_success
  assert_output "boolean"
}

@test "@typeof: returns type at nested path" {
  run printing @typeof '{"a":{"b":[1,2]}}' '.a.b'
  assert_success
  assert_output "array"
}

@test "@typeof: returns null for missing path" {
  run printing @typeof '{"a":1}' '.b'
  assert_success
  assert_output "null"
}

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

@test "@encode_string: escapes bash text for JSON" {
  run printing @encode_string $'a\n"b'
  assert_success
  assert_output '"a\n\"b"'
}

@test "@merge: combines two objects" {
  run printing @merge '{"a":1}' '{"b":2}'
  assert_success
  assert_struct '{"a":1,"b":2}'
}

@test "@merge: right side wins on conflict" {
  run printing @merge '{"a":1,"b":2}' '{"b":99}'
  assert_success
  assert_struct '{"a":1,"b":99}'
}

@test "@merge: empty left returns right" {
  run printing @merge '{}' '{"a":1}'
  assert_success
  assert_struct '{"a":1}'
}

@test "@merge: empty right returns left" {
  run printing @merge '{"a":1}' '{}'
  assert_success
  assert_struct '{"a":1}'
}

@test "@merge: both empty returns empty" {
  run printing @merge '{}' '{}'
  assert_success
  assert_struct '{}'
}

@test "@merge: arrays replace by default" {
  run printing @merge '{"t":["a"]}' '{"t":["c"]}'
  assert_success
  assert_struct '{"t":["c"]}'
}

@test "@merge: arrays union de-dupes and sorts on conflict" {
  @obj at31 '.arrays' union
  run printing @merge '{"t":["b","a"]}' '{"t":["a","c"]}' "$at31"
  assert_success
  assert_struct '{"t":["a","b","c"]}'
}

@test "@merge: arrays concat keeps duplicates and order" {
  @obj at32 '.arrays' concat
  run printing @merge '{"t":["a"]}' '{"t":["a","b"]}' "$at32"
  assert_success
  assert_struct '{"t":["a","a","b"]}'
}

@test "@merge: explicit replace strategy matches the default" {
  @obj at33 '.arrays' replace
  run printing @merge '{"t":["a"]}' '{"t":["c"]}' "$at33"
  assert_success
  assert_struct '{"t":["c"]}'
}

@test "@merge: union only unions matching keys, others pass through" {
  @obj at34 '.arrays' union
  run printing @merge '{"t":["a"],"keep":1}' '{"t":["b"],"add":2}' "$at34"
  assert_success
  assert_struct '{"t":["a","b"],"keep":1,"add":2}'
}

@test "@merge: nounset-safe when called without an options object" {
  run bash -c "source \"\$SHELLOPS_DIR/.envrc\"; import \"\$SHELLOPS_DIR/lib/structs/api.sh\"; set -u; @merge merged '{\"a\":1}' '{\"b\":2}'; println \"\$merged\""
  assert_success
  assert_struct '{"a":1,"b":2}'
}

@test "@deepmerge: recursively merges nested objects" {
  run printing @deepmerge '{"a":{"x":1}}' '{"a":{"y":2}}'
  assert_success
  assert_struct '{"a":{"x":1,"y":2}}'
}

@test "@deepmerge: right side wins on scalar conflict" {
  run printing @deepmerge '{"a":{"x":1}}' '{"a":{"x":9}}'
  assert_success
  assert_struct '{"a":{"x":9}}'
}

@test "@deepmerge: shallow merge differs from @merge on nesting" {
  run printing @merge '{"a":{"x":1}}' '{"a":{"y":2}}'
  assert_success
  assert_struct '{"a":{"y":2}}'
}

@test "@deepmerge: nested arrays replace by default" {
  run printing @deepmerge '{"a":{"t":["x"]}}' '{"a":{"t":["y"]}}'
  assert_success
  assert_struct '{"a":{"t":["y"]}}'
}

@test "@deepmerge: union applies to nested arrays at any depth" {
  @obj at35 '.arrays' union
  run printing @deepmerge '{"a":{"t":["x"]}}' '{"a":{"t":["y","x"]}}' "$at35"
  assert_success
  assert_struct '{"a":{"t":["x","y"]}}'
}

@test "@deepmerge: nounset-safe when called without an options object" {
  run bash -c "source \"\$SHELLOPS_DIR/.envrc\"; import \"\$SHELLOPS_DIR/lib/structs/api.sh\"; set -u; @deepmerge merged '{\"a\":{\"x\":1}}' '{\"a\":{\"y\":2}}'; println \"\$merged\""
  assert_success
  assert_struct '{"a":{"x":1,"y":2}}'
}

@test "@option: returns a present value" {
  run printing @option '{"arrays":"union"}' arrays replace
  assert_success
  assert_output 'union'
}

@test "@option: falls back to default when absent" {
  run printing @option '{}' arrays replace
  assert_success
  assert_output 'replace'
}

@test "@option: falls back to default when null" {
  run printing @option '{"arrays":null}' arrays replace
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

@test "@keys: returns object keys sorted" {
  run printing @keys '{"b":2,"a":1}'
  assert_success
  assert_struct '["a","b"]'
}

@test "@keys: empty object returns empty array" {
  run printing @keys '{}'
  assert_success
  assert_struct '[]'
}

@test "@scalar: string passes through" {
  run printing @scalar '{"name":"alice"}' '.name'
  assert_success
  assert_output 'alice'
}

@test "@scalar: array yields first element" {
  run printing @scalar '{"tags":["x","y"]}' '.tags'
  assert_success
  assert_output 'x'
}

@test "@scalar: null/missing yields empty string" {
  run printing @scalar '{"a":1}' '.missing'
  assert_success
  assert_output ''
}

@test "@scalar: a missing field after a found one is empty, not the earlier answer" {
  @scalar found '{"dependency":"node"}' '.dependency'
  @scalar missing '{"dependency":"node"}' '.dependency_default'
  assert_equal "$found" 'node'
  assert_equal "$missing" ''
}

@test "@scalar: number is stringified" {
  run printing @scalar '{"n":42}' '.n'
  assert_success
  assert_output '42'
}

@test "@take: first two of three elements" {
  run printing @take '[1,2,3]' 2
  assert_success
  assert_struct '[1,2]'
}

@test "@take: n larger than length returns full array with warning" {
  run --separate-stderr printing @take '[1,2]' 10
  assert_success
  assert_struct '[1,2]'
  assert [ "$stderr" = "WARN: @take: requested 10 elements but array only has 2" ]
}

@test "@take: n zero returns empty array" {
  run printing @take '[1,2,3]' 0
  assert_success
  assert_struct '[]'
}

@test "@take: rejects non-array" {
  run printing @take '{}' 1
  assert_failure
}

@test "@take: rejects non-integer n" {
  run printing @take '[1]' x
  assert_failure
}

@test "@entries: converts object to key-value array" {
  run printing @entries '{"a":1,"b":2}'
  assert_success
  assert_struct '[{"key":"a","value":1},{"key":"b","value":2}]'
}

@test "@entries: empty object returns empty array" {
  run printing @entries '{}'
  assert_success
  assert_struct '[]'
}

@test "@entries: nested values are preserved" {
  run printing @entries '{"x":{"nested":true}}'
  assert_success
  assert_struct '[{"key":"x","value":{"nested":true}}]'
}

@test "@entries: type guard rejects array" {
  run printing @entries '[1,2,3]'
  assert_failure
}

@test "@entries: type guard rejects string" {
  run printing @entries '"hello"'
  assert_failure
}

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

  run printing @load "$LOAD_DIR/data.json" "$LOAD_DIR/s.json"
  assert_success
  assert_struct '{"name":"alice","age":30}'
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

  run printing @load "$LOAD_DIR/data.json" "$LOAD_DIR/s.json"
  assert_failure
  assert_output --partial "missing required field 'age'"
  __load_teardown
}

@test "@load: data file not found fails" {
  run printing @load "/nonexistent/data.json" "/nonexistent/schema.json"
  assert_failure
  assert_output --partial "data file not found"
}

@test "@load: invalid JSON fails" {
  __load_setup
  printf 'not json' > "$LOAD_DIR/data.json"
  cat > "$LOAD_DIR/s.json" <<'SCHEMA'
{"type":"object"}
SCHEMA

  run printing @load "$LOAD_DIR/data.json" "$LOAD_DIR/s.json"
  assert_failure
  assert_output --partial "invalid JSON"
  __load_teardown
}

@test "@from_yaml: an object reads as a compact struct" {
  run printing @from_yaml $'a: 1\nb:\n  c: two\n'
  assert_success
  assert_struct '{"a":1,"b":{"c":"two"}}'
}

@test "@to_yaml: a struct writes as YAML that @from_yaml reads back" {
  run printing @to_yaml '{"prefix":"T","tickets":[{"key":"T-1","blocked_by":["T-2"]}]}'
  assert_success
  assert_line "prefix: T"
  assert_line "  - key: T-1"
  @from_yaml at36 "$output"
  assert_equal "$(json_of "$at36")" '{"prefix":"T","tickets":[{"key":"T-1","blocked_by":["T-2"]}]}'
}

@test "@from_yaml: a list reads as a struct array" {
  run printing @from_yaml $'- x\n- y\n'
  assert_success
  assert_struct '["x","y"]'
}

@test "@from_yaml: a quoted value keeps its punctuation" {
  run printing @from_yaml $'k: \'a: b, c\'\n'
  assert_success
  assert_struct '{"k":"a: b, c"}'
}

@test "@from_yaml: text that is not yaml fails" {
  run printing @from_yaml $'a: [\n'
  assert_failure
}

@test "@from_codeblock: bare JSON compacts" {
  run printing @from_codeblock $'{\n  "a": 1\n}\n'
  assert_success
  assert_struct '{"a":1}'
}

@test "@from_codeblock: strips markdown json fence" {
  run printing @from_codeblock "$(printf '%s\n' '```json' '{"x":2}' '```')"
  assert_success
  assert_struct '{"x":2}'
}

@test "@from_codeblock: invalid payload fails" {
  run printing @from_codeblock 'not json'
  assert_failure
}

@test "@to_codeblock: default lang json" {
  run printing @to_codeblock '{"a":1}'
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
  run printing @to_codeblock '{"b":2}' ""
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
  @to_codeblock wrapped '{"k":true}'
  @from_codeblock out "$wrapped"
  assert_equal "$(json_of "$out")" '{"k":true}'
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

@test "@jq: runs a .jq file against input" {
  local script_file
  script_file="$(mktemp --suffix=.jq)"
  echo '[.items[] | .name]' > "$script_file"

  run printing @jq "$script_file" '{"items":[{"name":"a"},{"name":"b"}]}'
  assert_success
  assert_struct '["a","b"]'
  rm -f "$script_file"
}

@test "@jq: passes extra args through to jq" {
  local script_file
  script_file="$(mktemp --suffix=.jq)"
  # shellcheck disable=SC2016
  echo '{result: .value, label: $lbl}' > "$script_file"

  run printing @jq "$script_file" '{"value":42}' --arg lbl "hello"
  assert_success
  assert_struct '{"result":42,"label":"hello"}'
  rm -f "$script_file"
}

@test "@jq: a filter that succeeds prints its result" {
  printf '.a\n' > "$BATS_TEST_TMPDIR/ok.jq"
  run printing @jq "$BATS_TEST_TMPDIR/ok.jq" '{"a":1}'
  assert_success
  assert_output "1"
}

@test "@jq: a filter that exits non-zero fails instead of printing nothing" {
  printf 'error("boom")\n' > "$BATS_TEST_TMPDIR/fail.jq"
  run printing @jq "$BATS_TEST_TMPDIR/fail.jq" '{}'
  assert_failure
}

@test "@awk: runs an awk program over stdin with the structs JSON runtime ahead of it" {
  # shellcheck disable=SC2016
  printf '{ print json_encode_string($0) }\n' > "$BATS_TEST_TMPDIR/quote.awk"
  run printing @awk "$BATS_TEST_TMPDIR/quote.awk" <<< 'a "b" c'
  assert_success
  assert_output '"a \"b\" c"'
}

@test "@awk: extra arguments reach awk, so a -v assignment does" {
  # shellcheck disable=SC2016
  printf '{ print name ":" $0 }\n' > "$BATS_TEST_TMPDIR/name.awk"
  run printing @awk "$BATS_TEST_TMPDIR/name.awk" -v name=row <<< 'x'
  assert_success
  assert_output 'row:x'
}

@test "@jq: a failing filter is named, so the failure is not silent" {
  printf 'error("boom")\n' > "$BATS_TEST_TMPDIR/fail.jq"
  run printing @jq "$BATS_TEST_TMPDIR/fail.jq" '{}'
  assert_output --partial "fail.jq"
  assert_output --partial "produced no result"
}

@test "@let: binds one field to the prefixed name in the caller's shell" {
  @let '{"title":"Fix it"}' __t__ title
  assert_equal "$__t__title" "Fix it"
}

@test "@let: binds several fields at once" {
  @let '{"title":"T","state":"opened","author":"blizz"}' __t__ title state author
  assert_equal "$__t__title" T
  assert_equal "$__t__state" opened
  assert_equal "$__t__author" blizz
}

@test "@let: a missing or null field binds the empty string" {
  @let '{"a":null}' __t__ a b
  assert_equal "$__t__a" ""
  assert_equal "$__t__b" ""
}

# shellcheck disable=SC2016  # the literal $HOME is the point: it must not expand
@test "@let: a value with every shell-special character binds as written" {
  @obj json '.v' "$(printf 'it'"'"'s $HOME `x` "q" \\ *\nline2')"
  @let "$json" __t__ v
  assert_equal "$__t__v" "$(printf 'it'"'"'s $HOME `x` "q" \\ *\nline2')"
}

@test "@let: a nested object binds as compact JSON a verb can read" {
  @let '{"o":{"a":1,"b":[1,2]}}' __t__ o
  @get at37 "$__t__o" '.b[1]'
  assert_equal "$at37" 2
  assert_equal "$(json_of "$__t__o")" '{"a":1,"b":[1,2]}'
}

@test "@let: numbers and booleans bind as their text" {
  @let '{"n":42,"f":false,"t":true}' __t__ n f t
  assert_equal "$__t__n" 42
  assert_equal "$__t__f" false
  assert_equal "$__t__t" true
}

@test "@let: prints nothing, so a caller has nothing to eval" {
  run @let '{"a":1}' __t__ a
  assert_success
  assert_output ""
}

@test "@let: refuses a key that is neither a shell name nor a dotted path" {
  run @let '{"a-b":1}' __t__ a-b
  assert_failure
  assert_output --partial "@let: 'a-b' is not a key"
}

@test "@let: a dotted key binds the value at that path, its segments joined" {
  @let '{"state":{"type":"closed","at":"today"},"id":7}' __t__ id state.type
  assert_equal "$__t__id" 7
  assert_equal "$__t__state_type" closed
}

@test "@let: a key of three segments binds all three, joined" {
  @let '{"a":{"b":{"c":"deep"}}}' __t__ a.b.c
  assert_equal "$__t__a_b_c" deep
}

@test "@let: a path binds the empty string when a segment is missing or not an object" {
  @let '{"a":{"b":1},"s":"text"}' __t__ a.missing s.b nowhere.at.all
  assert_equal "$__t__a_missing" ""
  assert_equal "$__t__s_b" ""
  assert_equal "$__t__nowhere_at_all" ""
}

@test "@let: a path to an object binds compact JSON a verb can read" {
  @let '{"a":{"b":{"c":[1,2]}}}' __t__ a.b
  @get at38 "$__t__a_b" '.c[1]'
  assert_equal "$at38" 2
}

@test "@let: refuses a dotted key with an empty segment" {
  run @let '{"a":1}' __t__ a..b
  assert_failure
  assert_output --partial "@let: 'a..b' is not a key"
}

@test "@let: refuses two keys of one call that would bind the same variable" {
  run @let '{"a":{"b":1},"a_b":2}' __t__ a.b a_b
  assert_failure
  assert_output --partial "binds a_b, which another key of this call already binds"
}

@test "@let / @unlet: the pair releases what a dotted key bound" {
  @let '{"state":{"type":"open"}}' __t__ state.type
  assert_equal "$__t__state_type" open
  @unlet __t__ state.type
  [ -z "${__t__state_type+set}" ]
}

@test "@let: refuses a prefix that cannot begin a variable name" {
  run @let '{"a":1}' 1x a
  assert_failure
  assert_output --partial "@let: '1x' cannot begin a variable name"
}

@test "@let / @unlet: the pair leaves the variables unset" {
  @let '{"a":"x","b":"y"}' __t__ a b
  assert_equal "$__t__a" x
  @unlet __t__ a b
  [ -z "${__t__a+set}" ]
  [ -z "${__t__b+set}" ]
}

@test "lib/structs/api.sh: a shell that sources it alone, under set -u, builds a value and reads it" {
  run bash -uc 'source "$SHELLOPS_DIR/lib/structs/api.sh"; @obj doc ".a" 1; @get value "$doc" ".a"; println "$value"'
  assert_success
  assert_output "1"
}

@test "api: loads in a fresh shell with a binary named import first on PATH, as ImageMagick puts one there" {
  exec_stub_reset
  stub_exec_forbidden import
  run env PATH="$EXEC_STUBS:$PATH" bash -c ". '$SHELLOPS_DIR/lib/structs/api.sh'; @true t; println \"\$t\""
  assert_success
  assert_output 'true'
}
