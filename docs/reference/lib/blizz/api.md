# lib/blizz/api.sh (module)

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

## Public functions

### `blizz_triage_enabled`

Whether Blizz should include this repo in automated issue triage.

Usage: blizz_triage_enabled "$manifest_json" && echo "opted in"

### `blizz_review_enabled`

Whether Blizz should participate in PR reviews for this repo.

Usage: blizz_review_enabled "$manifest_json" && echo "opted in"

### `blizz_development_enabled`

Whether Blizz can perform agentic development tasks in this repo.

Usage: blizz_development_enabled "$manifest_json" && echo "opted in"

## Private functions


