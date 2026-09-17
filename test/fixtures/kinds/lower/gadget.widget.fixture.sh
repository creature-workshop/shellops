#!/bin/sh
# Generated from test/fixtures/kinds/lower/gadget.widget.op.sh by kinds_lower. Edit the source, not this file.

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
