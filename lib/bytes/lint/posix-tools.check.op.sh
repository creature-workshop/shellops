#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/bytes/lint/_posix_tools.sh"

:<<'DOC'
The posix-tools check: one lint check plugin. See shell-lint's shell/lint/registry.sh for
what the methods mean.
DOC
@check.posix-tools() {
  @summary() {
    println "base64, sha256sum and uuidgen are not POSIX tools; lib/bytes, lib/digest and lib/random do their work."
  }

  @languages() {
    @arr __bytes__lint__posix_tools_languages__out shell
    println "$__bytes__lint__posix_tools_languages__out"
  }

  @scopes() {
    @arr __bytes__lint__posix_tools_scopes__out code
    println "$__bytes__lint__posix_tools_scopes__out"
  }

  @hint() {
    println \
      "Call bytes__base64, digest__sha256 or random__uuid. Each runs on od," \
      "printf and awk as POSIX defines them." \
      "A call the modules cannot replace, such as a sha256sum of a file of" \
      "many megabytes, keeps '# posix-tools-check: allow' on the line, or" \
      "within the three lines above it, saying why."
  }

  @run() {
    bytes__lint__no_posix_stand_ins "$@"
  }
}
