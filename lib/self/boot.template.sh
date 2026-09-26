#!/bin/sh
# shellcheck disable=SC2034  # the seeds are read by shellops' seed module, never here
set -e

: <<'CONST'
This repository's boot: the seeds its Strata LIDs are drawn from, the doc
seed and the line seed that are its corpus's identity (ADR.11@strata), and
the hand-off to shellops, whose init installs, compiles and puts ops on the
path. Written by shellops' init, which rewrites it when its shape changes
and keeps the seeds; not for hands (ADR 000047).
CONST
SHELLOPS_DOC_SEED=@@DOC_SEED@@

# CONST: The line seed, the other half of the corpus's identity.
SHELLOPS_LINE_SEED=@@LINE_SEED@@

here="$(cd "$(dirname "$0")/.." && pwd)"
git -C "$here" submodule update --init -- '@@SHELLOPS@@'
exec "$here/@@SHELLOPS@@/init" "$@"
