#!/usr/bin/env bash

:<<'DOC'
The default ladder: dev, alpha, beta, rc and stable, and the branches of ADR
000020 at its three sites, box, staging and public, the forge sets shellops
itself promotes across. See lib/promotion/ladder.sh for what the roles mean.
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
      box)     __ladder_default__box "$2" ;;
      staging) __ladder_default__staging "$2" ;;
      public)  __ladder_default__public "$2" ;;
      *)
        error "The default ladder knows the sites box, staging and public, not '$1'."
        return 1
        ;;
    esac
  }
}

: <<'DOC'
The box's branches a tag at <rung> moves: staging from beta, preview from
rc, released at stable.
DOC
__ladder_default__box() {
  case "$1" in
    beta)   @arr staging ;;
    rc)     @arr staging preview ;;
    stable) @arr staging preview released ;;
    *)      @arr ;;
  esac
}

: <<'DOC'
The staging duo's branches a tag at <rung> moves: main from beta.
DOC
__ladder_default__staging() {
  case "$1" in
    beta|rc|stable) @arr main ;;
    *)              @arr ;;
  esac
}

: <<'DOC'
The public duo's branches a tag at <rung> moves: preview from rc, main at
stable.
DOC
__ladder_default__public() {
  case "$1" in
    rc)     @arr preview ;;
    stable) @arr preview main ;;
    *)      @arr ;;
  esac
}
