#!/bin/sh

:<<'DOC'
A widget the lowering tests read: two roles, one calling the other, a
helper beside them, a heredoc inside a role, and this doc, which names
@run in prose and stays as it is.
DOC
@widget.gadget() {
  @summary() {
    cat <<'EOF'
    @run is a role; this text is what the shell prints, not code.
EOF
    @run "$@"
  }

  @run() {
    __gadget__count "$@" || return 1
    # A sibling name, @run_all, is not this role and stays.
  }

  # A helper the roles call; not a role, carried as it is.
  __gadget__count() {
    printf '%s\n' "$#"
  }
}
