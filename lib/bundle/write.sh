# shellcheck shell=sh

: <<'DOC'
Writes the lines on stdin to the file <path>, with the shell's builtins
alone, so a bundle writes its files without starting a subprocess for each.
A bundle inlines this above its first file (lib/bundle/api.sh says how).

Usage: __bundle__write <path> <<'DELIMITER'
DOC
__bundle__write() {
  while IFS= read -r __bundle__write__line; do
    printf '%s\n' "$__bundle__write__line"
  done > "$1"
}
