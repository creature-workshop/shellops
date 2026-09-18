# lib/testing/frameworks/rust_doctest/report.sh (fragment)

What a doctest run of a suite leaves behind: the report directory, the JUnit
path the escape join reads, and the translation of libtest's text output into
that report, each doctest keyed by its repo-relative file.

## Private functions

`__rust_doctest__report_dir`, `__rust_doctest__junit_path`, `__rust_doctest__package_roots_map`, `__rust_doctest__root_pair`, `__rust_doctest__junit`

