#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/lint/templates/api.sh"

:<<'DOC'
The job-lands-once lint check. lib/lint/registry.sh explains a check's
roles; lib/lint/templates/api.sh explains the templates block in lint.json.
DOC
@check.job-lands-once() {
  @summary() {
    printf '%s\n' "A template's job runs once per merge request, in the landing run: every rule that matches a merge-request pipeline also requires the landing mark."
  }

  @languages() {
    @arr yaml
  }

  @scopes() {
    @arr code
  }

  @hint() {
    printf '%s\n' \
      "Add the landing mark from lint.json's templates.mark to each if: that" \
      "matches merge_request_event. If the job must run on every push (a" \
      "governance check, a preview), list its template under" \
      "templates.every_push instead."
  }

  @run() {
    lint__templates__job_lands_once "$@"
  }
}
