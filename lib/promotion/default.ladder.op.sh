#!/usr/bin/env bash

:<<'DOC'
The default ladder: dev, alpha, beta, rc and stable, and the branches of ADR
000020 with the rung each names, at its three sites, box, staging and public,
the forge sets shellops itself promotes across. See lib/promotion/ladder.sh for what the roles mean.
DOC
@ladder.default() {
  @summary() {
    printf '%s\n' "dev, alpha, beta, rc, stable; the branches of ADR 000020 on the box, the staging duo and the public duo."
  }

  @rungs() {
    @arr dev alpha beta rc stable
  }

  @branches() {
    case "$1" in
      box)     __ladder_default__box ;;
      staging) __ladder_default__staging ;;
      public)  __ladder_default__public ;;
      *)
        error "The default ladder knows the sites box, staging and public, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'DOC'
The box's branches and the rung each names: staging from beta, preview from
rc, released at stable.
DOC
__ladder_default__box() {
  @obj \
    '.staging'  beta \
    '.preview'  rc \
    '.released' stable
}

: <<'DOC'
The staging duo's one branch and the rung it names: main from beta.
DOC
__ladder_default__staging() {
  @obj '.main' beta
}

: <<'DOC'
The public duo's branches and the rung each names: preview from rc, main
at stable.
DOC
__ladder_default__public() {
  @obj \
    '.preview' rc \
    '.main'    stable
}
