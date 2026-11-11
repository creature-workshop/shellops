#!/usr/bin/env bats
# What only the SILT backend does (lib/structs/silt/backend.sh): it reads a
# value written as SILT, as SILT on one line, or as JSON; it prints a map or
# a list as a SILT document and a scalar in its JSON spelling; it starts no
# jq; it carries the verbs beyond the ported list that SILT has a verb for;
# it validates through strata, following a reference to another schema
# file; it runs a jq expression through the installed jq with the document
# translated, and refuses it by name when none is installed; and its own
# splits leave the caller's IFS as they found it.

# The case programs are single-quoted on purpose: they expand inside the
# child shell the backend runs in, never here.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash
}

# Runs one structs program in a fresh shell on the SILT backend.
on_silt() {
  STRUCTS_BACKEND=silt bash -c ". '$SHELLOPS_DIR/.envrc'; $1"
}

@test "a value written as JSON, as SILT, and as SILT on one line reads as the same struct" {
  run on_silt '
    json="{\"a\":[1,2]}"
    @compact silt "$json"
    __structs__each "[$json]"; flat="$__structs__RESULT"
    @get a "$json" ".a[1]"; @get b "$silt" ".a[1]"; @get c "$flat" ".a[1]"
    printf "%s|%s|%s\n" "$a" "$b" "$c"
  '
  assert_success
  assert_output "2|2|2"
}

@test "a map or a list prints as a SILT document, and a scalar in its JSON spelling" {
  run on_silt '@obj o ".name" bats ".tags" "[\"a\"]"; println "$o"; @first x "[\"x\"]"; println "$x"; @first y "[3]"; println "$y"; @first z "[null]"; println "$z"'
  assert_success
  assert_output "$(printf '0."name":str="bats"\n0."tags":list\n1.0:str="a"\n"x"\n3\nnull')"
}

@test "a map or a list of one member prints as its one-line document, and reads back" {
  run on_silt '@obj o ".a" "[1]"; @get a "$o" ".a"; @len n "$a"; @typeof t "$a"; printf "%s|%s|%s\n" "$a" "$n" "$t"'
  assert_success
  assert_output '0.0:int=1|1|array'
}

@test "a JSON number that opens like a SILT line is read as the number" {
  run on_silt '@push l "[]" 0.5; println "$l"'
  assert_success
  assert_output '0.0:float=0.5'
}

@test "text that is no struct joins a list as a string, a quote and a backslash inside it kept" {
  run on_silt '@push l "[]" "say \"hi\" \\ there"; @get v "$l" ".[0]"; println "$v"'
  assert_success
  assert_output 'say "hi" \ there'
}

@test "the verbs start no jq" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  run strace -f -qq -e trace=execve -o "$BATS_TEST_TMPDIR/trace" \
    env STRUCTS_BACKEND=silt bash -c ". '$SHELLOPS_DIR/.envrc'"'
      @obj o ".name" bats ".n" 3
      @arr tags a b
      @set o "$o" ".tags" "$tags"
      @get name "$o" ".name"; @typeof t "$o"; @get tags "$o" ".tags"; @len n "$tags"; @join j "$tags" ,
      @let "$o" __t__ name n
      @obj more ".n" 4
      @merge m "$o" "$more"
    '
  assert_success
  run grep -c 'execve("[^"]*/jq"' "$BATS_TEST_TMPDIR/trace"
  assert_output 0
}

@test "let: binds in the caller's shell without a subshell, so the bindings outlive the call" {
  run on_silt '@let "{\"name\":\"bats\",\"n\":{\"x\":1}}" __t__ name n.x; printf "%s|%s\n" "$__t__name" "$__t__n_x"'
  assert_success
  assert_output 'bats|1'
}

@test "validate: a struct that meets the schema passes, and one that does not fails with each error on stderr" {
  printf '%s\n' '{"type":"object","required":["name"],"properties":{"n":{"type":"integer"}}}' > "$BATS_TEST_TMPDIR/schema.json"

  run on_silt "@validate '{\"name\":\"x\",\"n\":1}' '$BATS_TEST_TMPDIR/schema.json'"
  assert_success
  assert_output ""

  run on_silt "@validate '{\"n\":\"one\"}' '$BATS_TEST_TMPDIR/schema.json'"
  assert_failure
  assert_line '$: missing required field '"'name'"
  assert_line '$.n: expected integer, got string'
}

@test "validate: a reference to another schema file resolves relative to the schema's directory, and through it" {
  mkdir -p "$BATS_TEST_TMPDIR/schema/parts"
  printf '%s\n' '{"type":"object","properties":{"n":{"$ref":"parts/num.json#/$defs/num"}}}' > "$BATS_TEST_TMPDIR/schema/root.json"
  printf '%s\n' '{"$defs":{"num":{"$ref":"../base.json#/$defs/whole"}}}' > "$BATS_TEST_TMPDIR/schema/parts/num.json"
  printf '%s\n' '{"$defs":{"whole":{"type":"integer"}}}' > "$BATS_TEST_TMPDIR/schema/base.json"

  run on_silt "@validate '{\"n\":1}' '$BATS_TEST_TMPDIR/schema/root.json'"
  assert_success

  run on_silt "@validate '{\"n\":\"one\"}' '$BATS_TEST_TMPDIR/schema/root.json'"
  assert_failure
  assert_line '$.n: expected integer, got string'
}

@test "validate: a missing schema file is refused by name" {
  run on_silt "@validate '{}' '$BATS_TEST_TMPDIR/none.json'"
  assert_failure
  assert_output --partial "@validate: schema file not found: $BATS_TEST_TMPDIR/none.json"
}

@test "merge: the right map wins a key, and the arrays option combines two lists" {
  run on_silt '
    @merge m1 "{\"a\":1,\"b\":2}" "{\"b\":3,\"c\":4}"; println "$m1"
    @obj concat ".arrays" concat
    @merge m2 "{\"t\":[1]}" "{\"t\":[1,2]}" "$concat"; println "$m2"
    @obj union ".arrays" union
    @merge m3 "{\"t\":[1]}" "{\"t\":[1,2]}" "$union"; println "$m3"
  '
  assert_success
  assert_output "$(printf '0."a":int=1\n0."b":int=3\n0."c":int=4\n0."t":list\n1.0:int=1\n1.1:int=1\n1.2:int=2\n0."t":list\n1.0:int=1\n1.1:int=2')"
}

@test "deepmerge: nested maps merge, and the arrays option reaches every depth" {
  run on_silt '
    @deepmerge m1 "{\"a\":{\"x\":1}}" "{\"a\":{\"y\":2}}"; println "$m1"
    @obj concat ".arrays" concat
    @deepmerge m2 "{\"a\":{\"t\":[1]}}" "{\"a\":{\"t\":[2]}}" "$concat"; println "$m2"
  '
  assert_success
  assert_output "$(printf '0."a":map\n1."x":int=1\n1."y":int=2\n0."a":map\n1."t":list\n2.0:int=1\n2.1:int=2')"
}

@test "pluck: the field of each element, null where an element lacks it" {
  run on_silt '@pluck p "[{\"name\":\"a\"},{\"name\":\"b\"},{}]" .name; println "$p"'
  assert_success
  assert_output "$(printf '0.0:str="a"\n0.1:str="b"\n0.2:null')"
}

@test "project: the keys a constructor names, in its order" {
  run on_silt '@project p "[{\"name\":\"a\",\"x\":1,\"y\":2}]" "{x, name}"; println "$p"'
  assert_success
  assert_output "$(printf '0.0:map\n1."x":int=1\n1."name":str="a"')"
}

@test "flatten: a tree of named nodes as one map keyed by the path to each" {
  run on_silt '@flatten f "{\"lib\":{\"owner\":\"a\",\"areas\":{\"log\":{\"owner\":\"b\"}}}}" areas; println "$f"'
  assert_success
  assert_output "$(printf '0."lib":map\n1."owner":str="a"\n0."lib.log":map\n1."owner":str="b"')"
}

@test "dump: a struct as JSON over several lines, as jq prints it" {
  run on_silt '@dump d "{\"a\":[1]}"; println "$d"'
  assert_success
  assert_output "$(printf '{\n  "a": [\n    1\n  ]\n}')"
}

@test "unwrap: an empty value prints nothing, as jq prints for no input" {
  run on_silt '@unwrap u ""; println "$u"'
  assert_success
  assert_output ''
}

@test "a verb that takes a jq expression runs through the installed jq, the document translated" {
  run on_silt '@arr l 1 2 3; @filter f "$l" ". > 1"; println "$f"'
  assert_success
  assert_struct '[2,3]'

  run on_silt '@obj o .a 1 .b 2; @dump d "$o" "del(.a)"; println "$d"'
  assert_success
  assert_output '{
  "b": 2
}'

  run on_silt '@obj a .x a; @obj b .x b; @arr l "$a" "$b"; @join j "$l" , ".x"; println "$j"'
  assert_success
  assert_output 'a,b'
}

@test "pluck: a path that is a jq expression reaches jq, so .field[] flattens the inner lists" {
  run on_silt '@pluck p "[{\"claimed\":[\"a\"]},{\"claimed\":[]},{\"claimed\":[\"b\",\"c\"]}]" ".claimed[]"; println "$p"'
  assert_success
  assert_struct '["a","b","c"]'
}

@test "a path that is a jq expression reaches jq, and a plain path never does" {
  run on_silt '@obj o .glob "*.rs"; @arr none; @get g "$o" ".glob | if type == \"array\" then . else [.] end" "$none"; println "$g"'
  assert_success
  assert_output '[
  "*.rs"
]'

  run on_silt '@obj i .id 3; @arr l "$i"; @get v "$l" ".[0].id // empty"; println "$v"'
  assert_success
  assert_output '3'

  run on_silt '@arr l 1 2; @obj o .a "$l"; @typeof t "$o" ".a | length"; println "$t"'
  assert_success
  assert_output 'number'

  run on_silt '__structs__silt__plain_path ".a.\"b-c\".[0]"; println "$__structs__silt__plain_path__answer"; __structs__silt__plain_path ".[]"; println "$__structs__silt__plain_path__answer"; __structs__silt__plain_path "."; println "$__structs__silt__plain_path__answer"'
  assert_success
  assert_output 'true
false
true'
}

@test "jq: a SILT document on stdin and a SILT --argjson value reach the script as JSON, and raw input as written" {
  run on_silt '@obj o .n 1; @arr l 2 3; println "$o" | jq -c --argjson other "$l" "[.n, \$other[]]"'
  assert_success
  assert_struct '[1,2,3]'

  run on_silt '@obj o .n 1; println "$o" | jq -c ".n"'
  assert_success
  assert_output '1'

  run on_silt '@obj o .n 1; @arr l 2 3; printf "%s\n\n%s\n" "$o" "$l" | jq -c "[.n, input[]]"'
  assert_success
  assert_struct '[1,2,3]'

  run on_silt '@from_codeblock c "$(printf "%s\n" "\`\`\`json" "{\"a\": 1}" "\`\`\`")"; println "$c"'
  assert_success
  assert_struct '{"a":1}'

  run on_silt 'printf "x" | jq -n "2"'
  assert_success
  assert_output '2'
}

@test "jq: an input file, a program file and an --arg value leave stdin alone, so a script read from stdin keeps its remaining lines" {
  printf '{"z":2}\n' > "$BATS_TEST_TMPDIR/in.json"
  printf '.z\n' > "$BATS_TEST_TMPDIR/prog.jq"
  run on_silt "printf 'ignored' | jq -c . '$BATS_TEST_TMPDIR/in.json'"
  assert_success
  assert_output '{"z":2}'

  run on_silt "@obj o .z 3; println \"\$o\" | jq -c -f '$BATS_TEST_TMPDIR/prog.jq'"
  assert_success
  assert_output '3'

  run on_silt "@obj o .n 1; println \"\$o\" | jq -c --arg k '$BATS_TEST_TMPDIR/in.json' '{k: \$k, n}'"
  assert_success
  assert_output "{\"k\":\"$BATS_TEST_TMPDIR/in.json\",\"n\":1}"

  run bash -euo pipefail <<EOT
STRUCTS_BACKEND=silt . '$SHELLOPS_DIR/.envrc'
jq -c . '$BATS_TEST_TMPDIR/in.json'
echo still-here
EOT
  assert_success
  assert_output '{"z":2}
still-here'
}

@test "a verb that takes a jq expression refuses by name when no jq is installed" {
  mkdir -p "$BATS_TEST_TMPDIR/nojq"
  for __f in /usr/bin/* /bin/*; do
    __b="$(basename "$__f")"
    [ "$__b" = jq ] && continue
    [ -e "$BATS_TEST_TMPDIR/nojq/$__b" ] || ln -s "$__f" "$BATS_TEST_TMPDIR/nojq/$__b" 2>/dev/null || true
  done
  PATH="$BATS_TEST_TMPDIR/nojq" command -v jq >/dev/null && skip "host jq outside /usr/bin and /bin"

  PATH="$BATS_TEST_TMPDIR/nojq" run on_silt '@join j "[\"a\"]" , ".x"'
  assert_failure
  assert_output --partial "@join with a template: needs the jq backend"

  PATH="$BATS_TEST_TMPDIR/nojq" run on_silt '@filter f "[1]" ". > 0"'
  assert_failure
  assert_output --partial "this verb needs the jq backend"
}

@test "push and sum refuse the wrong kind of value in the jq backend's words" {
  run on_silt '@push l "{}" ".tags" 1'
  assert_failure
  assert_output --partial "append: expected array at '.tags', got 'null'"

  run on_silt '@sum s "{\"a\":1}"'
  assert_failure
  assert_output --partial "@sum: expected array, got 'object'"
}

@test "the backend's own splits leave IFS as they found it, unset or set" {
  run on_silt '
    set -u
    run="$(printf "\036a\036{\"k\":1}")"
    unset IFS
    __structs__silt__collect "$run" >/dev/null
    printf "%s|" "${IFS-unset}"
    IFS=":"
    __structs__silt__collect "$run" >/dev/null
    printf "%s\n" "$IFS"
  '
  assert_success
  assert_output "unset|:"
}

@test "@sort_by orders by the first path, then by the next, and keeps the order of elements that tie" {
  run on_silt '
    @sort_by s "[{\"n\":\"b\",\"at\":2},{\"n\":\"a\",\"at\":2},{\"n\":\"c\"}]" .at .n
    @pluck names "$s" .n; @join j "$names" ,; println "$j"
    @sort_by whole "[3,1,2]"; @join j "$whole" ,; println "$j"
    @sort_by empty "[]" .at; println "$empty"
  '
  assert_success
  assert_output "$(printf 'c,a,b\n1,2,3\n[]')"
}

@test "@sort_by fails when the value at a path is an object" {
  run on_silt '@sort_by s "[{\"a\":{}}]" .a'
  assert_failure
  assert_output --partial "sort_by orders by scalars, not by a map, in the element at index 0"
}

@test "@group_by puts the elements with the same value in one array, the arrays in the order of the values" {
  run on_silt '@group_by g "[\"b\",\"a\",\"b\"]"; println "$g"; @group_by empty "[]"; println "$empty"'
  assert_success
  assert_output "$(printf '0.0:list\n1.0:str="a"\n0.1:list\n1.0:str="b"\n1.1:str="b"\n[]')"
}

@test "@min and @max return the element that orders first and last, by a path when one is given, and null for an empty array" {
  run on_silt '
    @min a "[3,1,2]"; @max b "[3,1,2]"
    @min c "[{\"n\":\"b\",\"at\":2},{\"n\":\"a\",\"at\":1}]" .at; @get cn "$c" .n
    @max d "[]"
    printf "%s|%s|%s|%s\n" "$a" "$b" "$cn" "$d"
  '
  assert_success
  assert_output "1|3|a|null"
}

@test "@from_entries builds an object from keys and values, and a key given twice has its last value" {
  run on_silt '
    @from_entries m "[{\"key\":\"a\",\"value\":1},{\"key\":\"b\",\"value\":[2]},{\"key\":\"a\",\"value\":3}]"; println "$m"
    @from_entries empty "[]"; println "$empty"
  '
  assert_success
  assert_output "$(printf '0."a":int=3\n0."b":list\n1.0:int=2\n{}')"
}

@test "@to_json prints a struct as one line of JSON, a scalar and an empty collection among them" {
  run on_silt '
    @to_json object "{\"a\": [1, \"two\", null], \"b\": {\"c\": true}, \"d\": {}, \"e\": []}"; println "$object"
    @obj built .name lib; @to_json built_text "$built"; println "$built_text"
    @to_json text "\"a b\""; println "$text"
    @to_json nothing null; println "$nothing"
  '
  assert_success
  assert_output "$(printf '%s\n' '{"a":[1,"two",null],"b":{"c":true},"d":{},"e":[]}' '{"name":"lib"}' '"a b"' 'null')"
}

@test "@pick keeps the members under the keys given, and @without leaves them out" {
  run on_silt '
    options="{\"title\":\"t\",\"token\":\"s\",\"body\":null}"
    @pick picked "$options" body title missing; println "$picked"
    @without shown "$options" token missing; println "$shown"
    @pick none "$options" missing; println "$none"
  '
  assert_success
  assert_output "$(printf '0."title":str="t"\n0."body":null\n0."title":str="t"\n0."body":null\n{}')"
}

@test "@filter with a predicate keeps the members the predicate answers true for, in an array and in an object" {
  run on_silt '
    reviews="[{\"n\":\"a\",\"state\":\"merged\"},{\"n\":\"b\",\"state\":\"open\"},{\"n\":\"c\",\"state\":\"merged\"}]"
    @filter kept "$reviews" silt__text_is .state merged
    @pluck names "$kept" .n; @join j "$names" ,; println "$j"
    @filter none "$reviews" silt__text_is .state closed; println "$none"
    @filter areas "[\"area/a\",\"type/fix\",\"\"]" silt__text_starts_with . area/; println "$areas"
    @filter members "{\"a\":1,\"b\":2}" silt__text_is_not . 1; println "$members"
  '
  assert_success
  assert_output "$(printf 'a,c\n[]\n0.0:str="area/a"\n0."b":int=2')"
}

@test "@filter with a predicate that calls @filter itself answers into the outer call's variable" {
  run on_silt '
    longer_than() { @len length "$3"; if [ "$length" -gt "$4" ]; then eval "$1=true"; else eval "$1=false"; fi; }
    has_long() { @filter long "$3" longer_than 1; @len count "$long"; if [ "$count" -gt 0 ]; then eval "$1=true"; else eval "$1=false"; fi; }
    @filter kept "[[[1,2]],[[1]],[[1],[2,3]]]" has_long
    @len n "$kept"; println "$n"
  '
  assert_success
  assert_output "2"
}

@test "the new list verbs and @filter with a predicate start no jq" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  run strace -f -qq -e trace=execve -o "$BATS_TEST_TMPDIR/trace" \
    env STRUCTS_BACKEND=silt bash -c ". '$SHELLOPS_DIR/.envrc'"'
      rows="[{\"n\":\"b\",\"at\":2},{\"n\":\"a\",\"at\":1}]"
      @filter kept "$rows" silt__text_is .n a
      @sort_by sorted "$rows" .at
      @group_by groups "$rows" .n
      @min least "$rows" .at
      @max greatest "$rows" .at
      @from_entries map "[{\"key\":\"a\",\"value\":1}]"
    '
  assert_success
  run grep -c 'execve("[^"]*/jq"' "$BATS_TEST_TMPDIR/trace"
  assert_output 0
}

@test "@member returns the value at a path with its type, and null where the path holds nothing" {
  run on_silt '
    doc="{\"n\":\"12\",\"b\":false,\"list\":[1],\"none\":null}"
    @member n "$doc" .n; @member b "$doc" .b; @member first "$doc" ".list[0]"; @member none "$doc" .none; @member missing "$doc" .missing
    printf "%s|%s|%s|%s|%s\n" "$n" "$b" "$first" "$none" "$missing"
    @obj copy .n "$n" .b "$b"; @typeof kind "$copy" .n; println "$kind"
  '
  assert_success
  assert_output "$(printf '"12"|false|1|null|null\nstring')"
}

@test "@run_awk runs an awk program over a struct in one awk, with a struct given by --with and a value given by --arg" {
  cat > "$BATS_TEST_TMPDIR/names.awk" <<'AWK'
# Prints the names of the main list that the other list does not hold, each
# with the prefix given, as a list.
function main(line) {
  tree_line(line)
}

BEGIN {
  OTHER = tree_ahead()
  ROOT = tree_open()
}

END {
  for (node = NODE_FIRST[OTHER]; node != 0; node = NODE_NEXT[node]) {
    held[text_of(node)] = 1
  }
  for (node = NODE_FIRST[ROOT]; node != 0; node = NODE_NEXT[node]) {
    if (!(text_of(node) in held)) {
      print_str(0, "kept", arg("prefix") text_of(node))
    }
  }
}

{ main($0) }
AWK
  run on_silt "@run_awk out '$BATS_TEST_TMPDIR/names.awk' '[\"a\",\"b\"]' --with '[\"a\"]' --arg prefix 'x/'; println \"\$out\""
  assert_success
  assert_output '0."kept":str="x/b"'
}
