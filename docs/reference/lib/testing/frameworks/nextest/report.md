# lib/testing/frameworks/nextest/report.sh (module)

What a nextest run of a suite leaves behind: the profile it runs under, the
tool config that defines that profile with the JUnit report enabled, and where
the report lands. Shared by the run and by every reader of the report.

## Private functions

`__nextest__profile`, `__nextest__junit_path`

