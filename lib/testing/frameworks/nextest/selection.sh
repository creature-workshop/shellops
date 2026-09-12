#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Narrowing a nextest run to the packages cargo's selection picked: the whole
workspace is still built, and only the run is filtered.
DOC

:<<'DOC'
@map callback: one package name as the nextest filterset term selecting it.

args:
  $1  Package name (wrapped)
DOC
__nextest__package_term() {
  printf 'package(%s)' "$(@unwrap "$1")"
}

:<<'DOC'
The nextest filterset selecting the given packages: their package() terms
joined with |. The whole workspace is still built; only the run narrows.

  __nextest__filterset '["alpha","zeta"]'  ->  package(alpha) | package(zeta)

args:
  $1  Package names (struct array)
DOC
__nextest__filterset() {
  @join "$(@map __nextest__package_term "$1")" ' | '
}
