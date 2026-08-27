setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

make_file() {
  local path="$1"
  mkdir -p "$TEST_PROJ/$(dirname "$path")"
  touch "$TEST_PROJ/$path"
}

# A $PROJ that is a git work tree, for the cases that turn on what the index
# holds rather than on what the tree holds.
setup_git_proj() {
  setup_proj
  git -C "$TEST_PROJ" init --quiet
}

# Puts the named files in the index -- the only way a file becomes discoverable
# in a git work tree.
track_files() {
  git -C "$TEST_PROJ" add -- "$@"
}
