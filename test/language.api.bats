#!/usr/bin/env bats

# What language a file is written in (lib/language/api.sh): by suffix, then
# by shebang, one file at a time or a tree at once.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/language/api.sh"
}

# Writes stdin to <name> under the test tmpdir and echoes the path.
fixture() {
  __fixture__path="$BATS_TEST_TMPDIR/${1}"
  mkdir -p "$(dirname "$__fixture__path")"
  cat > "$__fixture__path"
  printf '%s' "$__fixture__path"
}

@test "language__of_path: shell by .sh and .bats suffix" {
  run language__of_path lib/x.sh
  assert_output "shell"

  run language__of_path test/x.bats
  assert_output "shell"
}

@test "language__of_path: awk and jq by suffix" {
  run language__of_path lib/scan.awk
  assert_output "awk"

  run language__of_path lib/flatten.jq
  assert_output "jq"
}

@test "language__of_path: rust by suffix, cargo by the manifest's name" {
  run language__of_path engine/cache/src/lib.rs
  assert_output "rust"

  run language__of_path engine/cache/Cargo.toml
  assert_output "cargo"

  run language__of_path Cargo.toml
  assert_output "cargo"

  run language__of_path engine/cache/Cargo.lock
  assert_output ""
}

@test "language__of_path: markdown by the .md suffix" {
  run language__of_path docs/decisions/000001-a-first.md
  assert_output "markdown"
}

@test "language__of_path: yaml by the .yml or .yaml suffix" {
  run language__of_path templates/shell--lint/template.yml
  assert_output "yaml"

  run language__of_path .github/workflows/release.yaml
  assert_output "yaml"
}

@test "language__of_path: shell by shebang on an extensionless file, sh or bash" {
  __bash="$(fixture cli/publish <<'FIX'
#!/usr/bin/env bash
true
FIX
)"
  __sh="$(fixture bin/tool <<'FIX'
#!/bin/sh -e
true
FIX
)"

  run language__of_path "$__bash"
  assert_output "shell"

  run language__of_path "$__sh"
  assert_output "shell"
}

@test "language__of_path: nothing for other files, missing files, and other shebangs" {
  __py="$(fixture bin/tool <<'FIX'
#!/usr/bin/env python3
print(1)
FIX
)"
  __txt="$(fixture notes.txt <<'FIX'
A shell script begins with a shebang.
FIX
)"

  run language__of_path "$__py"
  assert_output ""

  run language__of_path "$__txt"
  assert_output ""

  run language__of_path "$BATS_TEST_TMPDIR/absent"
  assert_output ""
}

@test "language__of_paths: one language-and-path line per file, in the order given" {
  fixture cli/tool <<'FIX' >/dev/null
#!/bin/sh
true
FIX
  fixture notes.txt <<'FIX' >/dev/null
notes
FIX

  run language__of_paths "$BATS_TEST_TMPDIR" "$(printf 'lib/x.sh\ncli/tool\nnotes.txt\nlib/f.jq')"
  assert_success
  assert_line --index 0 "$(printf 'shell\tlib/x.sh')"
  assert_line --index 1 "$(printf 'shell\tcli/tool')"
  assert_line --index 2 "$(printf '\tnotes.txt')"
  assert_line --index 3 "$(printf 'jq\tlib/f.jq')"
}
