#!/usr/bin/env bats

# Covers action rust build-release's CLI contract: exactly which characters
# separate --bins names and which do not, the up-front validate error a name
# cargo would refuse gets (list punctuation earns a whitespace hint), how
# --bin and --bins accumulate and which name the tarball takes, and the
# outdir / crate-path handling.

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/actions/rust/build-release"
  TMP="$(mktemp -d)"
}

teardown() {
  rm -rf "$TMP"
}

: <<'DOC'
Print the names append_bin_names parses out of $1, joined with "|".

The separator is a character no case below feeds in, so one name containing a
comma reads differently from two names split on one.

  names_from "api worker"   ->  api|worker
  names_from "api,worker"   ->  api,worker
DOC
names_from() {
  @arr __names_from__empty
  @join __names_from__out "$(append_bin_names "$1" "$__names_from__empty")" '|'
  println "$__names_from__out"
}

: <<'DOC'
Print one "BIN:<name>" line per binary main would build, in build order,
followed by "TARBALL:<name>" for the name the tarball takes.

The triple lookup, per-binary build and packaging calls are stubbed, so this
exercises the flag loop without invoking cargo.

  parsed_bins --bin api --bins worker  ->  BIN:api BIN:worker TARBALL:api
DOC
parsed_bins() {
  bash -c '
    . "$SHELLOPS_DIR/actions/rust/build-release"
    xplat__build_triples() { echo "x86_64-unknown-linux-gnu"; }
    __build_release__build_one() { @unwrap __build_release__build_one__text "$1"; printf "BIN:%s\n" "$__build_release__build_one__text" >&2; }
    tarball__create_all() { printf "TARBALL:%s\n" "$2" >&2; @arr __tarball__create_all__out; println "$__tarball__create_all__out"; }
    tarball__save_artifacts() { :; }
    main "$@"
  ' _ --version 1.0.0 --outdir "$TMP/out" "$@" 2>&1 \
    | grep -E '^(BIN|TARBALL):' \
    | tr '\n' ' ' \
    | sed 's/ $//'
}

@test "--bins: a space separates names" {
  [ "$(names_from "api worker")" = "api|worker" ]
}

@test "--bins: a run of spaces separates names once" {
  [ "$(names_from "api    worker")" = "api|worker" ]
}

@test "--bins: a tab separates names" {
  [ "$(names_from "$(printf 'api\tworker')")" = "api|worker" ]
}

@test "--bins: a newline separates names" {
  [ "$(names_from "$(printf 'api\nworker')")" = "api|worker" ]
}

@test "--bins: a carriage return separates names" {
  [ "$(names_from "$(printf 'api\rworker')")" = "api|worker" ]
}

@test "--bins: a CRLF separates names, so Windows-authored YAML splits" {
  [ "$(names_from "$(printf 'api\r\nworker')")" = "api|worker" ]
}

@test "--bins: a form feed separates names" {
  [ "$(names_from "$(printf 'api\fworker')")" = "api|worker" ]
}

@test "--bins: a vertical tab separates names" {
  [ "$(names_from "$(printf 'api\vworker')")" = "api|worker" ]
}

@test "--bins: a non-breaking space is not a separator; the name keeps it" {
  [ "$(names_from "$(printf 'api\302\240worker')")" = "$(printf 'api\302\240worker')" ]
}

@test "--bins: a name holding a non-breaking space errors at validate" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "$(printf 'api\302\240worker')" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name"
}

@test "--bins: leading and trailing whitespace yields no empty name" {
  [ "$(names_from "   api worker   ")" = "api|worker" ]
}

@test "--bins: a comma-delimited list errors up front, citing name and input" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "api,worker" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name 'api,worker'"
  assert_output --partial 'from --bins "api,worker"'
  assert_output --partial '--bins "api worker"'
}

@test "--bins: a comma then a space leaves the comma on the first name, which errors" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "api, worker" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name 'api,'"
  assert_output --partial 'from --bins "api, worker"'
}

@test "--bins: a colon-delimited list errors up front with the whitespace hint" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "api:worker" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name 'api:worker'"
  assert_output --partial '--bins "api worker"'
}

@test "--bins: a semicolon-delimited list errors up front with the whitespace hint" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "api;worker" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name 'api;worker'"
  assert_output --partial '--bins "api worker"'
}

@test "--bin: a name cargo would refuse errors up front, without the list hint" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bin "api.worker" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name 'api.worker'"
  assert_output --partial "from --bin api.worker"
  refute_output --partial "HINT:"
}

@test "--bin: a name with an embedded newline errors up front" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bin "$(printf 'api\nworker')" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name"
}

@test "--bin: a leading-hyphen name errors up front instead of reaching cargo as a flag" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bin "-api" \
    --version 1.0.0
  assert_failure
  assert_output --partial "invalid binary name '-api'"
}

@test "--bins: an empty string yields no names" {
  @arr empty
  @len count "$(append_bin_names "" "$empty")"
  [ "$count" -eq 0 ]
}

@test "--bins: a whitespace-only string yields no names" {
  @arr empty
  @len count "$(append_bin_names "$(printf ' \t\n ')" "$empty")"
  [ "$count" -eq 0 ]
}

@test "--bins: a lone name yields exactly that name" {
  [ "$(names_from "api")" = "api" ]
}

@test "append_bin_names: appends onto a non-empty array" {
  @arr empty
  run append_bin_names "worker cron" "$(append_bin_names api "$empty")"
  assert_success
  @join joined "$output" '|'
  [ "$joined" = "api|worker|cron" ]
}

@test "--bin: repeats accumulate in argv order, first is the tarball name" {
  [ "$(parsed_bins --bin api --bin worker --bin cron)" \
    = "BIN:api BIN:worker BIN:cron TARBALL:api" ]
}

@test "--bins: repeats accumulate in argv order" {
  [ "$(parsed_bins --bins api --bins worker)" \
    = "BIN:api BIN:worker TARBALL:api" ]
}

@test "--bin before --bins: names accumulate in argv order" {
  [ "$(parsed_bins --bin api --bins "worker cron")" \
    = "BIN:api BIN:worker BIN:cron TARBALL:api" ]
}

@test "--bins before --bin: the tarball takes the first --bins name" {
  [ "$(parsed_bins --bins "worker cron" --bin api)" \
    = "BIN:worker BIN:cron BIN:api TARBALL:worker" ]
}

@test "parse_args: parsed flags and a -- passthrough tail survive together" {
  result="$(bash -c '
    . "$SHELLOPS_DIR/actions/rust/build-release"
    xplat__build_triples() { echo "x86_64-unknown-linux-gnu"; }
    __build_release__build_one() {
      @unwrap __bin "$1"
      shift 3
      printf "BIN:%s CARGO:%s\n" "$__bin" "$*" >&2
    }
    tarball__create_all() { printf "TARBALL:%s\n" "$2" >&2; @arr __tarball__create_all__out; println "$__tarball__create_all__out"; }
    tarball__save_artifacts() { :; }
    main "$@"
  ' _ --bin api --version 1.0.0 --outdir "$TMP/out" -- --no-default-features --locked 2>&1 \
    | grep '^BIN:'
  )"
  [ "$result" = "BIN:api CARGO:--no-default-features --locked" ]
}

@test "resolve_outdir: creates a relative path under cwd" {
  output="$(cd "$TMP" && resolve_outdir ./dist)"
  [ "$output" = "$TMP/dist" ]
  [ -d "$TMP/dist" ]
}

@test "build-release: --bins empty creates outdir, logs the skip and exits 0" {
  run env -C "$TMP" bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "" \
    --version 1.0.0 \
    --outdir ./dist
  assert_success
  assert_output --partial "--bins is empty: nothing to build"
  [ -d "$TMP/dist" ]
}

@test "build-release: empty --bins still requires --version" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" --bins ""
  assert_failure
  assert_output --partial "--version is required"
}

@test "build-release: missing --bin errors" {
  run bash "$SHELLOPS_DIR/actions/rust/build-release" --version 1.0.0
  assert_failure
  assert_output --partial "--bin is required"
}

@test "build-release: --crate-path leaves a relative outdir at the start cwd" {
  mkdir -p "$TMP/crate"
  run env -C "$TMP" bash "$SHELLOPS_DIR/actions/rust/build-release" \
    --bins "" \
    --version 1.0.0 \
    --outdir ./dist \
    --crate-path crate
  assert_success
  [ -d "$TMP/dist" ]
  [ ! -d "$TMP/crate/dist" ]
}
