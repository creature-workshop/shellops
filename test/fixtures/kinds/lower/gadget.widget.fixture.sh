#!/bin/sh
# GENERATED FILE. DO NOT EDIT.
# Lowered from test/fixtures/kinds/lower/gadget.widget.op.sh by kinds__lower. Any edit here is lost at the next
# ops compile, and CI refuses the bundle while this file differs from what
# its source lowers to. Edit the source.

:<<'DOC'
A widget the lowering tests read: two methods, one calling the other, a
helper beside them, a heredoc inside a method, and this doc, which names
@run in prose and stays as it is.
DOC
gadget_summary() {
  cat <<'EOF'
    @run is a method; this text is what the shell prints, not code.
EOF
  gadget_run "$@"
}

gadget_run() {
  __gadget__count "$@" || return 1
  # A sibling name, @run_all, is not this method and stays.
}

# A helper the methods call; not a method, carried as it is.
__gadget__count() {
  printf '%s\n' "$#"
}
