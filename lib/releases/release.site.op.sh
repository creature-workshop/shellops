#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/releases/_release_site.sh"

:<<'DOC'
The release site: a release of the version on a repository's forge, with the
version's release notes as its body. _release_site.sh beside this file says
how; see lib/sites/api.sh for what the methods mean.
DOC
@site.release() {
  @summary() {
    println "A release on a repository's forge: the version's tag gets a release there, with its release notes."
  }

  @put() {
    __releases__release_site__put "$1" "$2" "$3"
  }
}
