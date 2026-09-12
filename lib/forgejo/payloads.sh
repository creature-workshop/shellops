#!/bin/sh

:<<'DOC'
The bodies Forgejo calls send.
DOC

__forgejo_api__release_body() {
  @dump "$1" "{tag_name,name,body,prerelease}"
}

__forgejo_api__pull_request_body() {
  @dump "$1" '{title,head,base,body,assignees,labels} | with_entries(select(.value != "" and .value != null))'
}

:<<'DOC'
The title and body a caller asked to change, as Forgejo's REST fields. An empty
field is omitted so a PATCH never blanks one it was not given.
DOC
__forgejo_api__pull_request_update_body() {
  __forgejo_api__pull_request_update_body__title="$(@get "$1" '.title')"
  __forgejo_api__pull_request_update_body__body="$(@get "$1" '.body')"
  __forgejo_api__pull_request_update_body__out="$(@obj)"

  if @defined "$__forgejo_api__pull_request_update_body__title"; then
    __forgejo_api__pull_request_update_body__out="$(
      @set \
        "$__forgejo_api__pull_request_update_body__out" \
        '.title' \
        "$__forgejo_api__pull_request_update_body__title"
    )"
  fi

  if @defined "$__forgejo_api__pull_request_update_body__body"; then
    __forgejo_api__pull_request_update_body__out="$(
      @set \
        "$__forgejo_api__pull_request_update_body__out" \
        '.body' \
        "$__forgejo_api__pull_request_update_body__body"
    )"
  fi

  printf '%s\n' "$__forgejo_api__pull_request_update_body__out"
}
