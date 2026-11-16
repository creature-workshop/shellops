#!/usr/bin/env bats
# shellcheck disable=SC2016  # asserted arg names are the contract's $1 $@, unexpanded
# lib/compile: a source under lib/ is a type plugin, a plugin of another
# kind, or a module; a type plugin's compiled path is its own with .op.sh as
# .sh, relative to the tree, and reads back to its source; the sources of an
# owner are the modules and type plugins its index holds, or its tree's when
# it has no index; the key changes with the index and with a source edited
# in place, and is empty without an index or without a source; each source
# writes what it compiles to under a tree,
# and a plugin that does not lower fails naming it after the rest are
# written; and a module's tree is its module node with a node per root
# function and per documented root assignment.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/compile/api.sh"
  PROJ="$BATS_TEST_TMPDIR/proj"
  WORK="$BATS_TEST_TMPDIR/work"
  mkdir -p "$PROJ/lib"
  git -C "$PROJ" init --quiet
  cd "$PROJ" || exit 1
}

# Prints the payload of the first node in the list of nodes $1 whose member
# $2 is $3, as compact JSON.
payload_where() {
  @filter __payload_where__found "$1" silt__text_is ".$2" "$3"
  json_at "$__payload_where__found" '.[0].payload'
}

# Writes stdin to <path> under PROJ, tracked.
tracked() {
  mkdir -p "$(dirname "$PROJ/$1")"
  cat > "$PROJ/$1"
  git -C "$PROJ" add "$1"
}

greet_module() {
  printf '#!/bin/sh\n\nhello() {\n  printf "hello\\n"\n}\n'
}

seconds_plugin() {
  cat <<'FIX'
#!/bin/sh

@type.seconds() {
  @is() {
    int_is "$1"
  }

  @from() {
    @is "$1" || return 1
    printf '%s\n' "$1"
  }
}
FIX
}

@test "compile__source_kind, compile__compiled_path and compile__source_of: a type plugin lowers to .type.sh at its own path, and reads back to its plugin" {
  assert_equal "$(compile__source_kind lib/structs/types/int.type.op.sh)" "$__compile__sources__KIND_TYPE"
  assert_equal "$(compile__source_kind lib/x.runner.op.sh)" "$__compile__sources__KIND_PLUGIN"
  assert_equal "$(compile__source_kind lib/git/api.sh)" "$__compile__sources__KIND_MODULE"

  assert_equal "$(compile__compiled_path lib/structs/types/int.type.op.sh)" "lib/structs/types/int.type.sh"
  assert_equal "$(compile__compiled_path lib/git/api.sh)" "lib/git/api.sh"
  assert_equal "$(compile__source_of lib/structs/types/int.type.sh)" "lib/structs/types/int.type.op.sh"
  assert_equal "$(compile__source_of lib/git/api.tree.json)" "lib/git/api.sh"
}

@test "compile__sources: the modules and type plugins an owner's index holds, never a plugin of another kind or a fixture under test, and its tree's when it has no index" {
  greet_module | tracked lib/greet.sh
  seconds_plugin | tracked lib/types/seconds.type.op.sh
  printf 'loaded by its kind\n' | tracked lib/x.runner.op.sh
  seconds_plugin | tracked test/fixtures/types/minutes.type.op.sh
  mkdir -p lib/untracked
  greet_module > lib/untracked/later.sh

  run compile__sources "$PROJ"
  assert_success
  assert_output "lib/greet.sh
lib/types/seconds.type.op.sh"

  __plain="$BATS_TEST_TMPDIR/plain"
  mkdir -p "$__plain/lib/types"
  greet_module > "$__plain/lib/greet.sh"
  seconds_plugin > "$__plain/lib/types/seconds.type.op.sh"
  run compile__sources "$__plain"
  assert_success
  assert_line "lib/greet.sh"
  assert_line "lib/types/seconds.type.op.sh"
}

@test "compile__key: a checksum over the sources' index entries and the text of each source edited in place, the same again once an edit is undone, empty for an owner with no index or with no source" {
  greet_module | tracked lib/greet.sh
  compile__key "$PROJ"
  assert_equal "$__compile__key__indexed" true
  __first="$__compile__key__key"
  assert [ -n "$__first" ]

  printf '\nbye() {\n  :\n}\n' >> lib/greet.sh
  compile__key "$PROJ"
  __edited="$__compile__key__key"
  assert [ "$__edited" != "$__first" ]

  printf '\nlater() {\n  :\n}\n' >> lib/greet.sh
  compile__key "$PROJ"
  assert [ "$__compile__key__key" != "$__edited" ]
  assert [ "$__compile__key__key" != "$__first" ]

  git -C "$PROJ" checkout --quiet -- lib/greet.sh
  compile__key "$PROJ"
  assert_equal "$__compile__key__key" "$__first"

  printf '\nbye() {\n  :\n}\n' >> lib/greet.sh
  git -C "$PROJ" add lib/greet.sh
  compile__key "$PROJ"
  assert [ "$__compile__key__key" != "$__first" ]

  compile__key "$BATS_TEST_TMPDIR"
  assert_equal "$__compile__key__indexed" false
  assert_equal "$__compile__key__key" ""

  git -C "$PROJ" rm -q --cached lib/greet.sh
  compile__key "$PROJ"
  assert_equal "$__compile__key__indexed" true
  assert_equal "$__compile__key__key" ""
}

@test "compile__key: the same edit made to another source gives another key" {
  greet_module | tracked lib/greet.sh
  greet_module | tracked lib/other.sh

  printf '\nbye() {\n  :\n}\n' >> lib/greet.sh
  compile__key "$PROJ"
  __greet_edited="$__compile__key__key"

  git -C "$PROJ" checkout --quiet -- lib/greet.sh
  printf '\nbye() {\n  :\n}\n' >> lib/other.sh
  compile__key "$PROJ"
  assert [ "$__compile__key__key" != "$__greet_edited" ]
}

@test "compile__key: a file the compile does not read that is edited, a source only touched, and a source removed without staging each leave the key as it is" {
  greet_module | tracked lib/greet.sh
  greet_module | tracked lib/other.sh
  printf 'not compiled\n' | tracked lib/x.runner.op.sh
  compile__key "$PROJ"
  __first="$__compile__key__key"

  printf 'edited\n' >> lib/x.runner.op.sh
  compile__key "$PROJ"
  assert_equal "$__compile__key__key" "$__first"

  touch -t 203001010000 lib/greet.sh
  compile__key "$PROJ"
  assert_equal "$__compile__key__key" "$__first"

  rm lib/other.sh
  compile__key "$PROJ"
  assert_equal "$__compile__key__key" "$__first"
}

@test "compile__each_source and compile__write: a type plugin lowers to its path, a module writes its tree, a plugin of another kind writes nothing, and a plugin that does not lower fails naming it after the rest are written" {
  greet_module | tracked lib/greet.sh
  seconds_plugin | tracked lib/types/seconds.type.op.sh
  printf 'loaded by its kind\n' | tracked lib/x.runner.op.sh

  run compile__each_source "$PROJ" "$WORK" "$(compile__sources "$PROJ")"
  assert_success
  assert [ -f "$WORK/lib/greet.tree.json" ]
  assert [ -f "$WORK/lib/types/seconds.type.sh" ]
  run grep -c '^seconds_is()' "$WORK/lib/types/seconds.type.sh"
  assert_output 1
  assert [ ! -e "$WORK/lib/x.runner.op.sh" ]

  printf '#!/bin/sh\n\n@type.half() {\n  @is() {\n    :\n  }\n}\n' | tracked lib/types/half.type.op.sh
  greet_module | tracked lib/later.sh
  run compile__each_source "$PROJ" "$WORK" "$(compile__sources "$PROJ")"
  assert_failure
  assert_output --partial "kind type, plugin half: does not define @from"
  assert [ -f "$WORK/lib/later.tree.json" ]
  assert [ ! -e "$WORK/lib/types/half.type.sh" ]
}

@test "compile__tree_text: a module's tree carries its doc and reach, a node per root function with its doc, line and visibility, and a documented constant" {
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.sh" lib/greet.sh
  run compile__tree_text lib/greet.sh
  assert_success
  assert_output "$(cat "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.json")"

  nodes="$(json_at "$(compile__tree_text lib/greet.sh)" .payload)"
  assert_equal "$(payload_where "$nodes" role reach)" '"module"'
  @filter functions "$nodes" silt__text_is .role function
  assert_equal "$(joined_at "$(plucked "$functions" .name)" . " ")" "greet __greet__lower undocumented"
  assert_equal "$(text_at "$(payload_where "$(payload_where "$nodes" name greet)" role contract)" '.[0].payload')" public
  assert_equal "$(joined_at "$(plucked "$(payload_where "$nodes" name undocumented)" .role)" . " ")" "line contract"
  @filter constants "$nodes" silt__text_is .role constant
  assert_equal "$(text_at "$constants" '.[0].name')" __greet__WORD
}

@test "compile__tree_text: the contract's args come from the doc's args section, one per parameter line, a deeper-indented line continuing the meaning above it" {
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.sh" lib/greet.sh
  nodes="$(json_at "$(compile__tree_text lib/greet.sh)" .payload)"
  __args="$(payload_where "$(payload_where "$(payload_where "$nodes" name greet)" role contract)" role args)"
  assert_equal "$(joined_at "$(plucked "$__args" .name)" . " ")" '$1 $@'
  assert_equal "$(text_at "$__args" '.[0].payload[0].payload')" "The name to greet, which may run on to a second line"

  cp "$SHELLOPS_DIR/lib/time/api.sh" lib/time.sh
  nodes="$(json_at "$(compile__tree_text lib/time.sh)" .payload)"
  backoff_args="$(payload_where "$(payload_where "$(payload_where "$nodes" name time__backoff)" role contract)" role args)"
  assert_equal "$(joined_at "$(plucked "$backoff_args" .name)" . " ")" '$1 $2'
  assert_equal "$(joined_at "$(plucked "$(payload_where "$(payload_where "$nodes" name __time__ampm)" role contract)" .role)" . " ")" visibility
}

@test "compile__tree_path and compile__has_tree: a module's tree sits beside its compiled copy, and a type plugin has none" {
  assert_equal "$(compile__tree_path lib/git/api.sh)" "lib/git/api.tree.json"
  assert_equal "$(compile__has_tree lib/git/api.sh)" true
  assert_equal "$(compile__has_tree lib/structs/types/int.type.op.sh)" false
  assert_equal "$(compile__has_tree lib/cli.template.sh)" false
}
