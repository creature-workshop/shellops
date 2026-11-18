#!/bin/sh

: <<'FRAGMENT'
Fixtures for the tectonic domain: a LaTeX source and a Tectonic document,
real files under fixtures/.
FRAGMENT

: <<'PUB_FUN'
Copies the fixture LaTeX document into directory $1, creating it, and prints
the document's path.
PUB_FUN
tectonic__fixture_source() {
  mkdir -p "$1"
  cp "$SHELLOPS_DIR/lib/tectonic/fixtures/report.tex" "$1/report.tex"
  echo "$1/report.tex"
}

: <<'PUB_FUN'
Copies the fixture Tectonic document into directory $1, creating it, and
prints that directory. The document declares two outputs, report and
report.draft, and the source of both is the fixture LaTeX document.

    tectonic__fixture_document /tmp/doc  ->  /tmp/doc
PUB_FUN
tectonic__fixture_document() {
  mkdir -p "$1/src"
  cp "$SHELLOPS_DIR/lib/tectonic/fixtures/Tectonic.toml" "$1/Tectonic.toml"
  cp "$SHELLOPS_DIR/lib/tectonic/fixtures/empty.tex" "$1/src/empty.tex"
  cp "$SHELLOPS_DIR/lib/tectonic/fixtures/report.tex" "$1/src/report.tex"
  echo "$1"
}
