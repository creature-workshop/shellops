#!/bin/sh

: <<'MODULE'
API for reading Blizz agent configuration from manifest.json.

Repos opt in to Blizz features by setting fields under the "blizz" key
in their manifest:

  {
    "blizz": {
      "triage": true
      "review": true
      "development": true
    }
  }
MODULE


: <<'DOC'
Whether Blizz should include this repo in automated issue triage.

Usage: blizz_triage_enabled "$manifest_json" && echo "opted in"
DOC
blizz_triage_enabled() {
  __blizz__triage_enabled__manifest="$1"
  __blizz__triage_enabled__enabled="$(@get "$__blizz__triage_enabled__manifest" '.blizz.triage' 'false')"
  [ "$__blizz__triage_enabled__enabled" = "true" ]
}

: <<'DOC'
Whether Blizz should participate in PR reviews for this repo.

Usage: blizz_review_enabled "$manifest_json" && echo "opted in"
DOC
blizz_review_enabled() {
  __blizz__review_enabled__manifest="$1"
  __blizz__review_enabled__enabled="$(@get "$__blizz__review_enabled__manifest" '.blizz.review' 'false')"
  [ "$__blizz__review_enabled__enabled" = "true" ]
}

: <<'DOC'
Whether Blizz can perform agentic development tasks in this repo.

Usage: blizz_development_enabled "$manifest_json" && echo "opted in"
DOC
blizz_development_enabled() {
  __blizz__development_enabled__manifest="$1"
  __blizz__development_enabled__enabled="$(@get "$__blizz__development_enabled__manifest" '.blizz.development' 'false')"
  [ "$__blizz__development_enabled__enabled" = "true" ]
}
