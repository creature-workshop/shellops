#!/bin/sh

: <<'FRAGMENT'
Fuzzing a Rust project with cargo-fuzz on the nightly toolchain: checking that
the targets build, replaying a corpus, and exploring for a bounded time, each
run from the project directory and pinned to the host tuple nightly rustc
reports.
FRAGMENT

: <<'PUB_FUN'
Prints the target tuple the nightly rustc builds for, e.g.
x86_64-unknown-linux-gnu.

Every fuzz command passes it as --target. cargo-fuzz otherwise takes that
default from its own compile triple, and the only Linux binary it publishes is
a musl one, which cannot carry the sanitizer cargo-fuzz always injects.
PUB_FUN
rust__nightly_host_tuple() {
  rustc +nightly --print host-tuple
}

rust__fuzz_check() {
  __rust__fuzz_check__project_dir="${1:?usage: rust__fuzz_check <project-dir> <target>}"
  __rust__fuzz_check__target="${2:?usage: rust__fuzz_check <project-dir> <target>}"

  rust__assert_cargo_tool cargo-fuzz || return 1
  __rust__fuzz_check__host="$(rust__nightly_host_tuple)"
  (
    cd "$__rust__fuzz_check__project_dir" || exit
    cargo +nightly fuzz check \
      --target "$__rust__fuzz_check__host" \
      "$__rust__fuzz_check__target"
  )
}

rust__fuzz_replay() {
  __rust__fuzz_replay__project_dir="${1:?usage: rust__fuzz_replay <project-dir> <target>}"
  __rust__fuzz_replay__target="${2:?usage: rust__fuzz_replay <project-dir> <target>}"

  rust__assert_cargo_tool cargo-fuzz || return 1
  __rust__fuzz_replay__host="$(rust__nightly_host_tuple)"
  (
    cd "$__rust__fuzz_replay__project_dir" || exit
    cargo +nightly fuzz run \
      --target "$__rust__fuzz_replay__host" \
      "$__rust__fuzz_replay__target" \
      -- \
      -runs=0
  )
}

rust__fuzz_explore() {
  __rust__fuzz_explore__project_dir="${1:?usage: rust__fuzz_explore <project-dir> <target> <seconds>}"
  __rust__fuzz_explore__target="${2:?usage: rust__fuzz_explore <project-dir> <target> <seconds>}"
  __rust__fuzz_explore__seconds="${3:?usage: rust__fuzz_explore <project-dir> <target> <seconds>}"

  rust__fuzz_validate_positive_integer "$__rust__fuzz_explore__seconds" "seconds"
  rust__assert_cargo_tool cargo-fuzz || return 1
  __rust__fuzz_explore__host="$(rust__nightly_host_tuple)"
  (
    cd "$__rust__fuzz_explore__project_dir" || exit
    mkdir -p "fuzz/artifacts/$__rust__fuzz_explore__target" "fuzz/corpus/$__rust__fuzz_explore__target"
    cargo +nightly fuzz run \
      --target "$__rust__fuzz_explore__host" \
      "$__rust__fuzz_explore__target" \
      -- \
      -max_total_time="$__rust__fuzz_explore__seconds"
  )
}

rust__fuzz_explore_minutes() {
  __rust__fuzz_explore_minutes__project_dir="${1:?usage: rust__fuzz_explore_minutes <project-dir> <target> <minutes>}"
  __rust__fuzz_explore_minutes__target="${2:?usage: rust__fuzz_explore_minutes <project-dir> <target> <minutes>}"
  __rust__fuzz_explore_minutes__minutes="${3:?usage: rust__fuzz_explore_minutes <project-dir> <target> <minutes>}"

  rust__fuzz_validate_positive_integer "$__rust__fuzz_explore_minutes__minutes" "minutes"
  rust__fuzz_explore "$__rust__fuzz_explore_minutes__project_dir" "$__rust__fuzz_explore_minutes__target" "$((__rust__fuzz_explore_minutes__minutes * 60))"
}

rust__fuzz_explore_minutes_nonblocking() {
  __rust__fuzz_explore_minutes_nonblocking__project_dir="${1:?usage: rust__fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"
  __rust__fuzz_explore_minutes_nonblocking__target="${2:?usage: rust__fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"
  __rust__fuzz_explore_minutes_nonblocking__minutes="${3:?usage: rust__fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"

  rust__fuzz_validate_positive_integer "$__rust__fuzz_explore_minutes_nonblocking__minutes" "minutes"
  if ! rust__fuzz_explore_minutes "$__rust__fuzz_explore_minutes_nonblocking__project_dir" "$__rust__fuzz_explore_minutes_nonblocking__target" "$__rust__fuzz_explore_minutes_nonblocking__minutes"; then
    log "Fuzz exploration exited non-zero; continuing so crash submission can collect artifacts."
  fi
}

rust__fuzz_validate_positive_integer() {
  __rust__fuzz_validate_positive_integer__value="${1:?usage: rust__fuzz_validate_positive_integer <value> <label>}"
  __rust__fuzz_validate_positive_integer__label="${2:?usage: rust__fuzz_validate_positive_integer <value> <label>}"

  case "$__rust__fuzz_validate_positive_integer__value" in
    *[!0-9]*|'')
      error "Fuzz $__rust__fuzz_validate_positive_integer__label must be a positive integer: $__rust__fuzz_validate_positive_integer__value"
      exit 1
      ;;
  esac

  if [ "$__rust__fuzz_validate_positive_integer__value" -eq 0 ]; then
    error "Fuzz $__rust__fuzz_validate_positive_integer__label must be a positive integer: $__rust__fuzz_validate_positive_integer__value"
    exit 1
  fi
}
