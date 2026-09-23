#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/templates/api.sh"

:<<'DOC'
The template-declares-inputs lint check. lib/lint/registry.sh explains a
check's roles; lib/lint/templates/api.sh explains the templates block in
lint.json.
DOC
@check.template-declares-inputs() {
  @summary() {
    printf '%s\n' "Every CI component template starts with a spec.inputs block, even an empty one."
  }

  @languages() {
    @arr yaml
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Add spec: with inputs: under it as the template's first document," \
      "before the ---. lint.json's templates.glob says which yaml files are" \
      "templates."
  }

  @run() {
    lint__templates__declares_inputs "$@"
  }
}
