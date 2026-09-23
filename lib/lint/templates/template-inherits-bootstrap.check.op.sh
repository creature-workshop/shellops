#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/templates/api.sh"

:<<'DOC'
The template-inherits-bootstrap lint check. lib/lint/registry.sh explains a
check's roles; lib/lint/templates/api.sh explains the templates block in
lint.json.
DOC
@check.template-inherits-bootstrap() {
  @summary() {
    printf '%s\n' "Only the base template defines before_script; every other job inherits it by extending the base job."
  }

  @languages() {
    @arr yaml
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Remove the job's before_script and extend the base job instead." \
      "lint.json's templates.base names the base template."
  }

  @run() {
    lint__templates__inherits_bootstrap "$@"
  }
}
