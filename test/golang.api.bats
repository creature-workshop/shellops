#!/usr/bin/env bats
# Covers lib/golang: where the toolchain and its tools land, whether the
# pinned version is on PATH, and what an install records. go is a stub on
# PATH that answers a version and logs the calls it gets.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/golang/api.sh"

  export PROJ="$BATS_TEST_TMPDIR/proj"
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export GOLANG_PREFIX="$BATS_TEST_TMPDIR/prefix"
  export GO_STUB_LOG="$BATS_TEST_TMPDIR/go.log"
  mkdir -p "$PROJ" "$GOLANG_PREFIX"
  unset GOPATH
}

stub_go() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat > "$BATS_TEST_TMPDIR/bin/go" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >> "$GO_STUB_LOG"
[ "\$1" = version ] && printf 'go version go$1 linux/amd64\n'
exit 0
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/go"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "golang__root / golang__gopath: the prefix's go, and GOPATH or the go tool home" {
  assert_equal "$(golang__root)" "$GOLANG_PREFIX/go"
  assert_equal "$(golang__gopath)" "$SHELLOPS_TOOLS_HOME/go"
  GOPATH="$BATS_TEST_TMPDIR/gopath" run golang__gopath
  assert_output "$BATS_TEST_TMPDIR/gopath"
}

@test "golang__archive_name: the archive go.dev publishes for this host" {
  run golang__archive_name 1.25.5
  assert_output "go1.25.5.$(xplat__os)-$(xplat__arch).tar.gz"
}

@test "golang__installed: false with no go on PATH or another version, true at the pinned one" {
  PATH="/nonexistent" run golang__installed 1.25.5
  assert_output false
  stub_go 1.24.0
  assert_equal "$(golang__installed 1.25.5)" false
  assert_equal "$(golang__installed 1.24.0)" true
}

@test "golang__install: without a version it fails, since ops.lock is the one pin" {
  run golang__install ""
  assert_failure
  assert_output --partial "ops.lock pins it"
}

@test "golang__install: a version already on PATH is only recorded, nothing is downloaded" {
  stub_go 1.25.5
  http__download() { printf 'downloaded\n' >> "$GO_STUB_LOG"; return 1; }

  run golang__install 1.25.5
  assert_success
  assert_output --partial "already installed"
  refute_line downloaded
  grep -qF "$GOLANG_PREFIX/go/bin" "$PROJ/.ops/cache/env.sh"
  grep -qF "$SHELLOPS_TOOLS_HOME/go/bin" "$PROJ/.ops/cache/env.sh"
}

@test "golang__install: the archive is extracted under the prefix, replacing the go that sat there" {
  stub_go 1.24.0
  mkdir -p "$GOLANG_PREFIX/go"
  touch "$GOLANG_PREFIX/go/stale"
  http__download() {
    mkdir -p "$BATS_TEST_TMPDIR/pack/go/bin"
    printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/pack/go/bin/go"
    tar -C "$BATS_TEST_TMPDIR/pack" -czf "$2" go
  }

  run golang__install 1.25.5
  assert_success
  [ -f "$GOLANG_PREFIX/go/bin/go" ]
  [ ! -f "$GOLANG_PREFIX/go/stale" ]
}

@test "golang__uninstall: removes the toolchain from under the prefix" {
  mkdir -p "$GOLANG_PREFIX/go/bin"
  golang__uninstall
  [ ! -d "$GOLANG_PREFIX/go" ]
}

@test "golang__install_package: builds the module at its version into the Go tool home and records its bin" {
  stub_go 1.25.5
  golang__install_package example.com/sometool 1.0.0
  assert_equal "$(tail -n 1 "$GO_STUB_LOG")" "install example.com/sometool@v1.0.0"
  grep -qF "$SHELLOPS_TOOLS_HOME/go/bin" "$PROJ/.ops/cache/env.sh"
}
