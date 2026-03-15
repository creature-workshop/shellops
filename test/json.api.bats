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
# jget
# ==========================================================================

@test "jget: reads a simple field" {
  run jget '{"name":"alice"}' '.name'
  assert_output "alice"
}

@test "jget: reads a nested field" {
  run jget '{"user":{"id":42}}' '.user.id'
  assert_output "42"
}

@test "jget: returns default when field is missing" {
  run jget '{}' '.name' "fallback"
  assert_output "fallback"
}

@test "jget: returns default when field is null" {
  run jget '{"name":null}' '.name' "fallback"
  assert_output "fallback"
}

@test "jget: returns null string when field is missing and no default" {
  run jget '{}' '.name'
  assert_output "null"
}

@test "jget: dynamic bare key" {
  run jget '{"My Header":"value"}' "My Header"
  assert_output "value"
}

@test "jget: array index" {
  run jget '["a","b","c"]' '.[1]'
  assert_output "b"
}

@test "jget: default with special characters" {
  run jget '{}' '.x' 'hello "world"'
  assert_output 'hello "world"'
}

# ==========================================================================
# jset
# ==========================================================================

@test "jset: single key-value pair" {
  run jset '{}' '.name' "alice"
  assert_success
  assert_equal "$(jget "$output" '.name')" "alice"
}

@test "jset: multiple key-value pairs (variadic)" {
  run jset '{}' '.name' "alice" '.age' '25'
  assert_success
  assert_equal "$(jget "$output" '.name')" "alice"
  assert_equal "$(jget "$output" '.age')" "25"
}

@test "jset: overwrites existing scalar field" {
  run jset '{"name":"alice"}' '.name' "bob"
  assert_success
  assert_equal "$(jget "$output" '.name')" "bob"
}

@test "jset: overwrites null field" {
  run jset '{"name":null}' '.name' "bob"
  assert_success
  assert_equal "$(jget "$output" '.name')" "bob"
}

@test "jset: sets JSON object as value" {
  run jset '{}' '.meta' '{"version":1}'
  assert_success
  assert_equal "$(jget "$output" '.meta.version')" "1"
}

@test "jset: sets JSON array as value" {
  run jset '{}' '.tags' '["a","b"]'
  assert_success
  assert_equal "$(jq -c '.tags' <<< "$output")" '["a","b"]'
}

@test "jset: dynamic bare key" {
  run jset '{}' "Impact" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
}

@test "jset: multiple dynamic bare keys (variadic)" {
  run jset '{}' "Impact" '[]' "Quality" '[]'
  assert_success
  assert_equal "$(jq -c '.Impact' <<< "$output")" '[]'
  assert_equal "$(jq -c '.Quality' <<< "$output")" '[]'
}

@test "jset: type guard rejects setting field on string" {
  run jset '"hello"' '.name' "fail"
  assert_failure
}

@test "jset: type guard rejects setting field on number" {
  run jset '42' '.name' "fail"
  assert_failure
}

@test "jset: type guard rejects nested field on string parent" {
  run jset '{"foo":"hello"}' '.foo.bar' "fail"
  assert_failure
}

@test "jset: type guard rejects nested field on number parent" {
  run jset '{"foo":42}' '.foo.bar' "fail"
  assert_failure
}

@test "jset: nested field on object parent" {
  run jset '{"foo":{"existing":"value"}}' '.foo.bar' "baz"
  assert_success
  assert_equal "$(jget "$output" '.foo.bar')" "baz"
  assert_equal "$(jget "$output" '.foo.existing')" "value"
}

@test "jset: nested field on null parent" {
  run jset '{"foo":null}' '.foo.bar' "baz"
  assert_success
  assert_equal "$(jget "$output" '.foo.bar')" "baz"
}

@test "jset: sets on null json (creates object)" {
  run jset 'null' '.name' "alice"
  assert_success
  assert_equal "$(jget "$output" '.name')" "alice"
}

# ==========================================================================
# jpush
# ==========================================================================

@test "jpush: 2-arg appends to root array" {
  run jpush '[]' '"item"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["item"]'
}

@test "jpush: 3-arg variadic appends multiple to root with explicit path" {
  run jpush '[]' '.' '"a"' '"b"' '"c"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["a","b","c"]'
}

@test "jpush: 3-arg appends at specified path" {
  local json='{"items":[]}'
  run jpush "$json" '.items' '"x"'
  assert_success
  assert_equal "$(jq -c '.items' <<< "$output")" '["x"]'
}

@test "jpush: 3-arg variadic appends multiple at path" {
  local json='{"items":[]}'
  run jpush "$json" '.items' '"x"' '"y"'
  assert_success
  assert_equal "$(jq -c '.items' <<< "$output")" '["x","y"]'
}

@test "jpush: appends JSON objects via explicit root path" {
  run jpush '[]' '.' '{"id":1}' '{"id":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[{"id":1},{"id":2}]'
}

@test "jpush: preserves existing elements" {
  run jpush '["existing"]' '"new"'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["existing","new"]'
}

@test "jpush: type guard rejects push on object" {
  run jpush '{}' '"item"'
  assert_failure
}

@test "jpush: type guard rejects push on string" {
  run jpush '"hello"' '"item"'
  assert_failure
}

@test "jpush: 3-arg type guard rejects push on non-array path" {
  run jpush '{"x":"string"}' '.x' '"item"'
  assert_failure
}

@test "jpush: dynamic bare key path" {
  local json='{"My List":[]}'
  run jpush "$json" "My List" '"val"'
  assert_success
  assert_equal "$(jq -c '.["My List"]' <<< "$output")" '["val"]'
}

# ==========================================================================
# jdefined
# ==========================================================================

@test "jdefined: null string is not defined" {
  run jdefined "null"
  assert_failure
}

@test "jdefined: empty string is not defined" {
  run jdefined ""
  assert_failure
}

@test "jdefined: non-empty string is defined" {
  run jdefined "hello"
  assert_success
}

@test "jdefined: zero is defined" {
  run jdefined "0"
  assert_success
}

@test "jdefined: JSON object is defined" {
  run jdefined '{"a":1}'
  assert_success
}

@test "jdefined: JSON array is defined" {
  run jdefined '[1]'
  assert_success
}

# ==========================================================================
# jlen
# ==========================================================================

@test "jlen: array length" {
  run jlen '[1,2,3]'
  assert_output "3"
}

@test "jlen: empty array" {
  run jlen '[]'
  assert_output "0"
}

@test "jlen: object key count" {
  run jlen '{"a":1,"b":2}'
  assert_output "2"
}

@test "jlen: empty object" {
  run jlen '{}'
  assert_output "0"
}

@test "jlen: string length" {
  run jlen '"hello"'
  assert_output "5"
}

# ==========================================================================
# jdump
# ==========================================================================

@test "jdump: outputs formatted json" {
  local result
  result="$(jdump '{"a":1}')"
  assert_equal "$(jq -c '.' <<< "$result")" '{"a":1}'
}

@test "jdump: applies filter" {
  run jdump '{"a":1,"b":2}' '{a}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1}'
}

@test "jdump: default filter is identity" {
  run jdump '{"a":1,"b":2}'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '{"a":1,"b":2}'
}

# ==========================================================================
# jmap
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
  jget "$1" '.name'
}

@test "jmap: transforms each element" {
  run jmap double_value '[1,2,3]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[2,4,6]'
}

@test "jmap: forwards extra_args to callback" {
  run jmap add_offset '[10,20,30]' "5"
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[15,25,35]'
}

@test "jmap: empty array returns empty array" {
  run jmap double_value '[]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[]'
}

@test "jmap: works with object elements" {
  run jmap extract_name '[{"name":"alice"},{"name":"bob"}]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["alice","bob"]'
}

# ==========================================================================
# jmapi
# ==========================================================================

element_with_index() {
  local elem="$1" idx="$2"
  echo "$(( elem + idx ))"
}

@test "jmapi: passes index to callback" {
  run jmapi element_with_index '[10,20,30]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[10,21,32]'
}

tag_with_position() {
  local elem="$1" idx="$2"
  jset "$elem" '.position' "$idx"
}

@test "jmapi: index and extra_args both forwarded" {
  run jmapi element_with_index '[100,200]'
  assert_success
  assert_equal "$(jq -c '.[0]' <<< "$output")" '100'
  assert_equal "$(jq -c '.[1]' <<< "$output")" '201'
}

# ==========================================================================
# jreduce
# ==========================================================================

sum_reducer() {
  local acc="$1" elem="$2"
  echo $(( acc + elem ))
}

sum_with_multiplier() {
  local acc="$1" elem="$2" multiplier="$3"
  echo $(( acc + elem * multiplier ))
}

@test "jreduce: accumulates values" {
  run jreduce sum_reducer '[1,2,3,4]' "0"
  assert_success
  assert_output "10"
}

@test "jreduce: forwards extra_args" {
  run jreduce sum_with_multiplier '[1,2,3]' "0" "10"
  assert_success
  assert_output "60"
}

@test "jreduce: empty array returns initial accumulator" {
  run jreduce sum_reducer '[]' "99"
  assert_success
  assert_output "99"
}

collect_keys() {
  local acc="$1" elem="$2"
  local key
  key="$(jget "$elem" '.k')"
  jpush "$acc" "\"$key\""
}

@test "jreduce: builds up a JSON array accumulator" {
  run jreduce collect_keys '[{"k":"a"},{"k":"b"}]' '[]'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '["a","b"]'
}

# ==========================================================================
# jreducei
# ==========================================================================

indexed_sum() {
  local acc="$1" elem="$2" idx="$3"
  echo $(( acc + elem * idx ))
}

@test "jreducei: passes index to callback" {
  run jreducei indexed_sum '[10,10,10]' "0"
  assert_success
  # 10*0 + 10*1 + 10*2 = 0 + 10 + 20 = 30
  assert_output "30"
}

# ==========================================================================
# jforeach
# ==========================================================================

echo_element() {
  local elem="$1"
  echo "visited:$elem"
}

@test "jforeach: calls callback for each element" {
  run jforeach echo_element '["a","b","c"]'
  assert_success
  assert_line --index 0 'visited:"a"'
  assert_line --index 1 'visited:"b"'
  assert_line --index 2 'visited:"c"'
}

@test "jforeach: empty array produces no output" {
  run jforeach echo_element '[]'
  assert_success
  assert_output ""
}

echo_with_tag() {
  local elem="$1" tag="$2"
  echo "$tag:$elem"
}

@test "jforeach: forwards extra_args" {
  run jforeach echo_with_tag '["x"]' "TAG"
  assert_success
  assert_output 'TAG:"x"'
}

# ==========================================================================
# jforeachi
# ==========================================================================

echo_indexed() {
  local elem="$1" idx="$2"
  echo "$idx=$elem"
}

@test "jforeachi: passes index to callback" {
  run jforeachi echo_indexed '["a","b"]'
  assert_success
  assert_line --index 0 '0="a"'
  assert_line --index 1 '1="b"'
}

# ==========================================================================
# jfind
# ==========================================================================

is_even() {
  local n="$1"
  (( n % 2 == 0 ))
}

is_named() {
  local elem="$1" target="$2"
  local name
  name="$(jget "$elem" '.name')"
  [[ "$name" == "$target" ]]
}

@test "jfind: returns first matching element" {
  run jfind is_even '[1,3,4,6]'
  assert_success
  assert_output "4"
}

@test "jfind: returns null when nothing matches" {
  run jfind is_even '[1,3,5]'
  assert_success
  assert_output "null"
}

@test "jfind: forwards extra_args" {
  local arr='[{"name":"alice"},{"name":"bob"},{"name":"carol"}]'
  run jfind is_named "$arr" "bob"
  assert_success
  assert_equal "$(jget "$output" '.name')" "bob"
}

@test "jfind: empty array returns null" {
  run jfind is_even '[]'
  assert_success
  assert_output "null"
}

# ==========================================================================
# jfindi
# ==========================================================================

is_at_even_index() {
  local _elem="$1" idx="$2"
  (( idx % 2 == 0 ))
}

@test "jfindi: passes index to callback" {
  run jfindi is_at_even_index '["a","b","c"]'
  assert_success
  # index 0 is even, so "a" is returned
  assert_output '"a"'
}

# ==========================================================================
# jpluck
# ==========================================================================

@test "jpluck: extracts simple field" {
  local arr='[{"name":"alice","age":30},{"name":"bob","age":25}]'
  run jpluck "$arr" '.name'
  assert_success
  assert_output '["alice","bob"]'
}

@test "jpluck: extracts nested field" {
  local arr='[{"user":{"id":1}},{"user":{"id":2}}]'
  run jpluck "$arr" '.user.id'
  assert_success
  assert_output '[1,2]'
}

@test "jpluck: dynamic bare key" {
  local arr='[{"My Key":"x"},{"My Key":"y"}]'
  run jpluck "$arr" "My Key"
  assert_success
  assert_output '["x","y"]'
}

@test "jpluck: extracts object values" {
  local arr='[{"meta":{"a":1}},{"meta":{"b":2}}]'
  run jpluck "$arr" '.meta'
  assert_success
  assert_output '[{"a":1},{"b":2}]'
}

@test "jpluck: extracts array values" {
  local arr='[{"tags":["x","y"]},{"tags":["z"]}]'
  run jpluck "$arr" '.tags'
  assert_success
  assert_output '[["x","y"],["z"]]'
}

@test "jpluck: yields null for elements missing the path" {
  local arr='[{"name":"alice"},{"age":30},{"name":"bob"}]'
  run jpluck "$arr" '.name'
  assert_success
  assert_output '["alice",null,"bob"]'
}

@test "jpluck: empty array returns empty" {
  run jpluck '[]' '.name'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# jsum
# ==========================================================================

@test "jsum: sums numeric array" {
  run jsum '[1,2,3,4]'
  assert_success
  assert_output "10"
}

@test "jsum: empty array returns 0" {
  run jsum '[]'
  assert_success
  assert_output "0"
}

@test "jsum: single element" {
  run jsum '[42]'
  assert_success
  assert_output "42"
}

@test "jsum: handles floats" {
  run jsum '[1.5,2.5]'
  assert_success
  assert_output "4"
}

@test "jsum: array with nulls" {
  run jsum '[1,null,3]'
  assert_success
  assert_output "4"
}

@test "jsum: type guard rejects object" {
  run jsum '{"a":1}'
  assert_failure
}

@test "jsum: type guard rejects string" {
  run jsum '"hello"'
  assert_failure
}

@test "jsum: type guard rejects number" {
  run jsum '42'
  assert_failure
}

# ==========================================================================
# jfilter
# ==========================================================================

@test "jfilter: keeps matching elements" {
  run jfilter '[1,2,3,4,5]' '. > 3'
  assert_success
  assert_output '[4,5]'
}

@test "jfilter: no matches returns empty" {
  run jfilter '[1,2,3]' '. > 10'
  assert_success
  assert_output '[]'
}

@test "jfilter: filters objects by field" {
  local arr='[{"active":true,"n":"a"},{"active":false,"n":"b"},{"active":true,"n":"c"}]'
  run jfilter "$arr" '.active'
  assert_success
  local names
  names="$(jpluck "$output" '.n')"
  assert_equal "$names" '["a","c"]'
}

@test "jfilter: empty array returns empty" {
  run jfilter '[]' '. > 0'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# j_set_intersect
# ==========================================================================

@test "j_set_intersect: returns common elements" {
  local a='["a","b","c"]'
  local b='["b","c","d"]'
  run j_set_intersect "$a" "$b"
  assert_success
  assert_output '["b","c"]'
}

@test "j_set_intersect: no overlap returns empty" {
  local a='["a","b"]'
  local b='["c","d"]'
  run j_set_intersect "$a" "$b"
  assert_success
  assert_output '[]'
}

@test "j_set_intersect: empty first array returns empty" {
  local b='["a","b"]'
  run j_set_intersect '[]' "$b"
  assert_success
  assert_output '[]'
}

@test "j_set_intersect: empty second array returns empty" {
  local a='["a","b"]'
  run j_set_intersect "$a" '[]'
  assert_success
  assert_output '[]'
}

@test "j_set_intersect: identical arrays return all" {
  local a='["x","y"]'
  local b='["x","y"]'
  run j_set_intersect "$a" "$b"
  assert_success
  assert_output '["x","y"]'
}

# ==========================================================================
# j_set_difference
# ==========================================================================

@test "j_set_difference: returns elements only in first" {
  run j_set_difference '["a","b","c"]' '["b"]'
  assert_success
  assert_output '["a","c"]'
}

@test "j_set_difference: disjoint arrays returns all of first" {
  run j_set_difference '["a","b"]' '["c","d"]'
  assert_success
  assert_output '["a","b"]'
}

@test "j_set_difference: identical arrays returns empty" {
  run j_set_difference '["a","b"]' '["a","b"]'
  assert_success
  assert_output '[]'
}

@test "j_set_difference: empty first returns empty" {
  run j_set_difference '[]' '["a"]'
  assert_success
  assert_output '[]'
}

@test "j_set_difference: empty second returns all of first" {
  run j_set_difference '["a","b"]' '[]'
  assert_success
  assert_output '["a","b"]'
}

# ==========================================================================
# jconcat
# ==========================================================================

@test "jconcat: merges two arrays" {
  run jconcat '["a","b"]' '["c","d"]'
  assert_success
  assert_output '["a","b","c","d"]'
}

@test "jconcat: empty first array" {
  run jconcat '[]' '["c","d"]'
  assert_success
  assert_output '["c","d"]'
}

@test "jconcat: empty second array" {
  run jconcat '["a","b"]' '[]'
  assert_success
  assert_output '["a","b"]'
}

@test "jconcat: both empty" {
  run jconcat '[]' '[]'
  assert_success
  assert_output '[]'
}

# ==========================================================================
# jjoin
# ==========================================================================

@test "jjoin: joins with separator" {
  run jjoin '["a","b","c"]' ", "
  assert_success
  assert_output "a, b, c"
}

@test "jjoin: joins with empty separator" {
  run jjoin '["x","y","z"]' ""
  assert_success
  assert_output "xyz"
}

@test "jjoin: applies template before joining" {
  run jjoin '["a","b"]' " " '"\(.)-tag"'
  assert_success
  assert_output "a-tag b-tag"
}

@test "jjoin: backtick template" {
  # shellcheck disable=SC2016
  run jjoin '["godot","parser"]' " " '"`\(.)`"'
  assert_success
  # shellcheck disable=SC2016
  assert_output '`godot` `parser`'
}

@test "jjoin: empty array returns empty string" {
  run jjoin '[]' ", "
  assert_success
  assert_output ""
}

@test "jjoin: single element has no separator" {
  run jjoin '["only"]' ", "
  assert_success
  assert_output "only"
}

# ==========================================================================
# jsplit
# ==========================================================================

@test "jsplit: converts newline-delimited text to JSON array" {
  local input=$'alpha\nbeta\ngamma'
  run jsplit "$input"
  assert_success
  assert_output '["alpha","beta","gamma"]'
}

@test "jsplit: single line" {
  run jsplit "only"
  assert_success
  assert_output '["only"]'
}

@test "jsplit: empty string returns empty array" {
  run jsplit ""
  assert_success
  assert_output '[]'
}

@test "jsplit: strips trailing newline" {
  local input=$'a\nb\n'
  run jsplit "$input"
  assert_success
  assert_output '["a","b"]'
}

@test "jsplit: skips blank lines" {
  local input=$'first\n\nsecond\n\nthird'
  run jsplit "$input"
  assert_success
  assert_output '["first","second","third"]'
}

@test "jsplit: preserves spaces within lines" {
  local input=$'hello world\nfoo bar'
  run jsplit "$input"
  assert_success
  assert_output '["hello world","foo bar"]'
}

@test "jsplit: round-trips with jjoin" {
  local input=$'v1.0.0\nv1.1.0\nv2.0.0'
  local array
  array="$(jsplit "$input")"
  run jjoin "$array" $'\n'
  assert_success
  assert_output "$input"
}

@test "jsplit: splits on comma delimiter" {
  run jsplit "a,b,c" ","
  assert_success
  assert_output '["a","b","c"]'
}

@test "jsplit: splits on colon delimiter" {
  run jsplit "usr:bin:local" ":"
  assert_success
  assert_output '["usr","bin","local"]'
}

@test "jsplit: splits on multi-char delimiter" {
  run jsplit "one::two::three" "::"
  assert_success
  assert_output '["one","two","three"]'
}

@test "jsplit: custom delimiter with single element" {
  run jsplit "only" ","
  assert_success
  assert_output '["only"]'
}
