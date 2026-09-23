# lib/testing/frameworks/nextest/report.sh (module)

What a nextest run of a suite leaves behind: the profile it runs under, the
tool config that defines that profile with the JUnit report enabled, and where
the report lands. Shared by the run and by every reader of the report.

## Public functions

### `testing__frameworks__nextest__junit_path`

The absolute path of the JUnit report a run of the suite leaves behind:
junit.xml under nextest's store directory for the profile, which sits in the
workspace's target directory (CARGO_TARGET_DIR when set). This is the path the
escape join reads, so the writer's config and the reader agree on it here.

  testing__frameworks__nextest__junit_path '{"manifest": "engine/Cargo.toml"}'
  -> $PROJ/engine/target/nextest/tia/junit.xml

args:
  $1  The effective suite config

| Argument | Meaning |
| --- | --- |
| `$1` | The effective suite config |

## Private functions

- `__testing__frameworks__nextest__profile`

## Constants and variables

### `__testing__frameworks__nextest__TOOL_CONFIG` (private constant)

The tool config every run loads beneath the repository's own nextest config:
it defines the profile a suite runs under, with the JUnit report enabled.

