#!/bin/sh

: <<'MODULE'
API for logging output to stderr.
MODULE

log() {
  echo "${1:-}" >&2
}

info() {
  echo "INFO: ${1:-}" >&2
}

warn() {
  echo "WARN: ${1:-}" >&2
}

error() {
  echo "ERROR: ${1:-}" >&2
}

fatal() {
  echo "FATAL: ${1:-}" >&2
}

hint() {
  echo "HINT: ${1:-}" >&2
}

prompt() {
  printf '%s' "${1:-}" >&2
}

log_banner() {
  __log_banner__msg="${1:-}"
  __log_banner__min_width=40
  __log_banner__msg_len="${#__log_banner__msg}"
  __log_banner__padding=4

  __log_banner__banner_len=$((__log_banner__msg_len + __log_banner__padding * 2))
  if [ "$__log_banner__banner_len" -lt "$__log_banner__min_width" ]; then
    __log_banner__banner_len="$__log_banner__min_width"
  fi

  __log_banner__banner_line="$(printf '%*s' "$__log_banner__banner_len" '' | tr ' ' '-')"

  __log_banner__total_padding=$((__log_banner__banner_len - __log_banner__msg_len))
  __log_banner__left_pad=$((__log_banner__total_padding / 2))
  __log_banner__right_pad=$((__log_banner__total_padding - __log_banner__left_pad))
  __log_banner__centered_msg="$(printf '%*s%s%*s' "$__log_banner__left_pad" '' "$__log_banner__msg" "$__log_banner__right_pad" '')"

  echo "$__log_banner__banner_line" >&2
  echo "$__log_banner__centered_msg" >&2
  echo "$__log_banner__banner_line" >&2
}
