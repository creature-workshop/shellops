#!/bin/sh

:<<'DOC'
A widget the lowering tests read: two methods, one calling the other, a
helper beside them, a heredoc inside a method, and this doc, which names
@run in prose and stays as it is.
DOC
@widget.gadget() {
  @summary() {
    cat <<'EOF'
    @run is a method; this text is what the shell prints, not code.
EOF
    @run "$@"
  }

  @run() {
    __gadget__count "$@" || return 1
    # A sibling name, @run_all, is not this method and stays.
  }

  # A helper the methods call; not a method, carried as it is.
  __gadget__count() {
    printf '%s\n' "$#"
  }
}
