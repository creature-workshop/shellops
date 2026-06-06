#!/bin/sh

: <<'DOC'
API for logging output to stderr.
DOC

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

log_banner() {
  _lb_msg="${1:-}"
  _lb_min_width=40
  _lb_msg_len="${#_lb_msg}"
  _lb_padding=4

  _lb_banner_len=$((_lb_msg_len + _lb_padding * 2))
  if [ "$_lb_banner_len" -lt "$_lb_min_width" ]; then
    _lb_banner_len="$_lb_min_width"
  fi

  _lb_banner_line="$(printf '%*s' "$_lb_banner_len" '' | tr ' ' '-')"

  _lb_total_padding=$((_lb_banner_len - _lb_msg_len))
  _lb_left_pad=$((_lb_total_padding / 2))
  _lb_right_pad=$((_lb_total_padding - _lb_left_pad))
  _lb_centered_msg="$(printf '%*s%s%*s' "$_lb_left_pad" '' "$_lb_msg" "$_lb_right_pad" '')"

  echo "$_lb_banner_line" >&2
  echo "$_lb_centered_msg" >&2
  echo "$_lb_banner_line" >&2
}
