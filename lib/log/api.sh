#!/bin/sh

: <<'MODULE'
API for logging output to stderr.
MODULE

log() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  echo "${1:-}" >&2
}

info() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  echo "INFO: ${1:-}" >&2
}

warn() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  echo "WARN: ${1:-}" >&2
}

error() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  echo "ERROR: ${1:-}" >&2
}

fatal() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  echo "FATAL: ${1:-}" >&2
}

hint() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  echo "HINT: ${1:-}" >&2
}

prompt() {  # public-name-check: allow -- .envrc loads the logging verbs into every process as its vocabulary
  printf '%s' "${1:-}" >&2
}

log__banner() {
  __log__banner__msg="${1:-}"
  __log__banner__min_width=40
  __log__banner__msg_len="${#__log__banner__msg}"
  __log__banner__padding=4

  __log__banner__banner_len=$((__log__banner__msg_len + __log__banner__padding * 2))
  if [ "$__log__banner__banner_len" -lt "$__log__banner__min_width" ]; then
    __log__banner__banner_len="$__log__banner__min_width"
  fi

  __log__banner__banner_line="$(printf '%*s' "$__log__banner__banner_len" '' | tr ' ' '-')"

  __log__banner__total_padding=$((__log__banner__banner_len - __log__banner__msg_len))
  __log__banner__left_pad=$((__log__banner__total_padding / 2))
  __log__banner__right_pad=$((__log__banner__total_padding - __log__banner__left_pad))
  __log__banner__centered_msg="$(printf '%*s%s%*s' "$__log__banner__left_pad" '' "$__log__banner__msg" "$__log__banner__right_pad" '')"

  echo "$__log__banner__banner_line" >&2
  echo "$__log__banner__centered_msg" >&2
  echo "$__log__banner__banner_line" >&2
}
