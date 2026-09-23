#!/bin/sh

:<<'FRAGMENT'
The bodies Forgejo calls send.
FRAGMENT

__forgejo__release_body() {
  @dump "$1" "{tag_name,name,body,prerelease}"
}

__forgejo__pull_request_body() {
  @dump "$1" '{title,head,base,body,assignees,labels} | with_entries(select(.value != "" and .value != null))'
}

:<<'FUN'
The title and body a caller asked to change, as Forgejo's REST fields. An empty
field is omitted so a PATCH never blanks one it was not given.
FUN
__forgejo__pull_request_update_body() {
  @let "$1" __forgejo__pull_request_update_body__ title body
  __forgejo__pull_request_update_body__out="$(@obj)"

  if @defined "$__forgejo__pull_request_update_body__title"; then
    __forgejo__pull_request_update_body__out="$(
      @set \
        "$__forgejo__pull_request_update_body__out" \
        '.title' \
        "$__forgejo__pull_request_update_body__title"
    )"
  fi

  if @defined "$__forgejo__pull_request_update_body__body"; then
    __forgejo__pull_request_update_body__out="$(
      @set \
        "$__forgejo__pull_request_update_body__out" \
        '.body' \
        "$__forgejo__pull_request_update_body__body"
    )"
  fi

  @unlet __forgejo__pull_request_update_body__ title body
  printf '%s\n' "$__forgejo__pull_request_update_body__out"
}
