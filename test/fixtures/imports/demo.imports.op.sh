#!/usr/bin/env bash

:<<'DOC'
A minimal import provider the registry tests load from a copied-in path.
DOC
@imports.demo() {
  @language() {
    printf 'demo\n'
  }

  @loaders() {
    @arr require
  }
}
