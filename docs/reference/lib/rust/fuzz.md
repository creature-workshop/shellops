# lib/rust/fuzz.sh (fragment)

Fuzzing a Rust project with cargo-fuzz on the nightly toolchain: checking that
the targets build, replaying a corpus, and exploring for a bounded time, each
run from the project directory and pinned to the host tuple nightly rustc
reports.

## Public functions

### `rust__nightly_host_tuple`

Prints the target tuple the nightly rustc builds for, e.g.
x86_64-unknown-linux-gnu.

Every fuzz command passes it as --target. cargo-fuzz otherwise takes that
default from its own compile triple, and the only Linux binary it publishes is
a musl one, which cannot carry the sanitizer cargo-fuzz always injects.

### `rust__fuzz_check`

*Undocumented.*

### `rust__fuzz_replay`

*Undocumented.*

### `rust__fuzz_explore`

*Undocumented.*

### `rust__fuzz_explore_minutes`

*Undocumented.*

### `rust__fuzz_explore_minutes_nonblocking`

*Undocumented.*

### `rust__fuzz_validate_positive_integer`

*Undocumented.*

## Private functions


