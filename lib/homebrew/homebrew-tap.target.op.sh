#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/homebrew/tap.sh"

:<<'DOC'
The homebrew-tap target: a Homebrew tap that gets the release's formula, the
plain one at stable and the -pre one below it. A target names its `.tap`,
and may name `.outdir`, `.asset_url` and `.artifact`. lib/targets/api.sh
says what the roles mean; lib/homebrew/tap.sh does the work.
DOC
@target.homebrew-tap() {
  @summary() {
    printf '%s\n' "A Homebrew tap, given the release's formula: plain at stable, -pre below it."
  }

  @reach() {
    __homebrew__tap__reach "$1" "$2"
  }
}
