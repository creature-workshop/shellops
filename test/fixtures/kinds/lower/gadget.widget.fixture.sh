#!/bin/sh
# GENERATED FILE. DO NOT EDIT.
# Lowered from test/fixtures/kinds/lower/gadget.widget.op.sh by kinds__lower. Any edit here is lost at the next
# ops compile, and CI refuses the bundle while this file differs from what
# its source lowers to. Edit the source.

:<<'DOC'
A widget the lowering tests read: two roles, one calling the other, a
helper beside them, a heredoc inside a role, and this doc, which names
@run in prose and stays as it is.
DOC
gadget_summary() {
  cat <<'EOF'
    @run is a role; this text is what the shell prints, not code.
EOF
  gadget_run "$@"
}

gadget_run() {
  __gadget__count "$@" || return 1
  # A sibling name, @run_all, is not this role and stays.
}

# A helper the roles call; not a role, carried as it is.
__gadget__count() {
  printf '%s\n' "$#"
}
