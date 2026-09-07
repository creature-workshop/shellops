#!/usr/bin/env bats

# Every jq filter the testing library ships compiles under the search paths its
# callers hand jq. jq 1.8.2 miscompiles a module two includes away from the
# filter that asked for it -- calls to its own siblings go unlinked and jq
# aborts -- so a filter can be unrunnable on one jq and fine on another, which
# only a compile of every filter catches.

setup() {
  load helpers/json_setup.bash
}

# The jq search paths every production caller passes: the testing module
# library, the structs one, and the coverage report library.
jq_search_paths() {
  printf '%s\n' \
    -L "$SHELLOPS_DIR/lib/testing/jq" \
    -L "$SHELLOPS_DIR/lib/structs/jq" \
    -L "$SHELLOPS_DIR/lib/coverage/jq"
}

# The argument names a filter reads, each bound to null so nothing but
# compilation is left to fail on. jq's own $ENV, $ORIGIN, $ARGS and $__loc__ are
# already bound and must not be shadowed.
filter_bindings() {
  local name
  while read -r name; do
    case "$name" in
      ENV | ORIGIN | ARGS | __loc__) continue ;;
    esac
    printf '%s\n%s\nnull\n' --argjson "$name"
  done < <(grep -o '\$[A-Za-z_][A-Za-z_0-9]*' "$1" | sed 's/^\$//' | sort -u)
}

# jq's exit status for one filter compiled against a null input. The module
# library is defs-only, so it is compiled the way a consumer reaches it rather
# than run as a program.
compile_status() {
  local file="$1"
  local -a argv=()
  mapfile -t -O "${#argv[@]}" argv < <(jq_search_paths)
  mapfile -t -O "${#argv[@]}" argv < <(filter_bindings "$file")

  if [[ "$file" == "$SHELLOPS_DIR/lib/testing/jq/"* ]]; then
    argv+=("include \"$(basename "$file" .jq)\"; .")
  else
    argv+=(-f "$file")
  fi

  printf 'null\n' | jq "${argv[@]}" > /dev/null 2>&1
  printf '%s\n' "$?"
}

# Prints true when jq got as far as running the program. A usage error (2), a
# compile error (3) and death by signal (128 and up) each mean it never did; a
# runtime error on the null input means it did.
jq_ran_the_program() {
  if [ "$1" -ne 2 ] && [ "$1" -ne 3 ] && [ "$1" -lt 128 ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}

@test "every testing jq filter compiles under its callers' search paths" {
  local file code broken=""
  while read -r file; do
    code="$(compile_status "$file")"
    if [ "$(jq_ran_the_program "$code")" != true ]; then
      broken="$broken ${file#"$SHELLOPS_DIR"/}(jq exit $code)"
    fi
  done < <(find "$SHELLOPS_DIR/lib/testing" -name '*.jq' | sort)

  [ -z "$broken" ] || fail "jq could not compile:$broken"
}

@test "the module library answers a consumer that includes it" {
  run jq -n -L "$SHELLOPS_DIR/lib/testing/jq" \
    'include "testing"; area_covers({paths:["lib"]}; "lib/x")'
  [ "$status" -eq 0 ]
  assert_output true
}
