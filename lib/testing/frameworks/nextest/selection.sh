#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'MODULE'
Narrowing a nextest run to the packages cargo's selection picked: the whole
workspace is still built, and only the run is filtered. Shared with every
runner that drives its tests through nextest.
MODULE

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
joined with |.

  __nextest__filterset '["alpha","zeta"]'  ->  package(alpha) | package(zeta)

args:
  $1  Package names (struct array)
DOC
__nextest__filterset() {
  @join "$(@map __nextest__package_term "$1")" ' | '
}

:<<'DOC'
Prints the arguments narrowing a nextest run to the given packages, one per
line (-E, then the filterset), or nothing for an empty selection, which runs
the whole workspace.

  __nextest__selection_args '["alpha","zeta"]'  ->  -E
                                                    package(alpha) | package(zeta)

args:
  $1  Package names (struct array)
DOC
__nextest__selection_args() {
  if @empty "$1"; then
    return 0
  fi
  printf '%s\n' -E "$(__nextest__filterset "$1")"
}
