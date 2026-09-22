#!/bin/sh

:<<'FRAGMENT'
How a Forgejo request is authorised: the token check and the headers.
FRAGMENT

__forgejo__validate_token() {
  __forgejo__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__forgejo__validate_token__token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$__forgejo__validate_token__token"
}

__forgejo__http_opts() {
  @obj '.auth' "token $1"
}
