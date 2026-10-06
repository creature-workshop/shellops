#!/usr/bin/env bash

:<<'DOC'
A certification of another kind than the forges' pipelines, for the tests
to load from a copied-in path: one check that always passes, named for the
certification.
DOC
@certification.checks() {
  @summary() {
    printf 'One check, which always passes.\n'
  }

  @certify() {
    @arr "$(@obj '.check' checks '.state' success '.url' "https://checks/$1")"
  }
}
