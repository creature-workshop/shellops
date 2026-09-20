#!/bin/sh

:<<'FRAGMENT'
The Forgejo generic package registry: files published under an owner by
package name and version, reachable at a plain URL, which is what a Homebrew
formula for a dev or alpha build points at.
FRAGMENT

# CONST: How many files the last forgejo_publish_package_files uploaded.
__forgejo_api__UPLOADED=0

# CONST: How many files the last forgejo_publish_package_files found in the registry already.
__forgejo_api__PRESENT=0

:<<'PUB_FUN'
Default options for a generic package file, with the owner from
manifest.json.

Usage: forgejo_new_package_options
PUB_FUN
forgejo_new_package_options() {
  @obj \
    '.owner'    "$(manifest_get org)" \
    '.package'  "" \
    '.version'  "" \
    '.filename' "" \
    '.filepath' "" \
    '.token'    ""
}

:<<'PUB_FUN'
Publishes every file the struct array $2 names into the package the options
$1 describe, each under its base name, and prints how many went up and how
many the registry already held. Fails on the first upload the registry
refuses.

  forgejo_publish_package_files "$options" '["./dist/a.tar.gz"]'  ->  {"uploaded":1,"present":0}
PUB_FUN
forgejo_publish_package_files() {
  __forgejo_api__UPLOADED=0
  __forgejo_api__PRESENT=0
  @foreach __forgejo_api__publish_package_file "$2" "$1" || return 1

  @obj \
    '.uploaded' "$__forgejo_api__UPLOADED" \
    '.present'  "$__forgejo_api__PRESENT"
}

:<<'PUB_FUN'
Uploads the file .filepath as .filename into the generic package .package
at .version under .owner, and prints true. Prints false when the registry
already holds a file of that name at that version, which Forgejo refuses
with a 409 and a rerun takes as done. Any other refusal fails with the
request's own message.

Usage: forgejo_upload_package_file "$package_options"
PUB_FUN
forgejo_upload_package_file() {
  __forgejo_api__package_file_complete "$1" || return 1
  __forgejo_upload_package_file__token="$(__forgejo_api__validate_token "$1")" || return 1

  __forgejo_api__put_package_file \
    "$(__forgejo_api__package_file_endpoint "$1")" \
    "$(@get "$1" '.filepath')" \
    "$(__forgejo_api__package_http_opts "$__forgejo_upload_package_file__token")"
}

:<<'FUN'
@foreach callback: uploads the wrapped path $1 with the package options $2
under its base name, and counts it as uploaded or already there.
FUN
__forgejo_api__publish_package_file() {
  __forgejo_api__publish_package_file__path="$(@unwrap "$1")"
  __forgejo_api__publish_package_file__name="${__forgejo_api__publish_package_file__path##*/}"
  __forgejo_api__publish_package_file__options="$(@set "$2" \
    '.filename' "$__forgejo_api__publish_package_file__name" \
    '.filepath' "$__forgejo_api__publish_package_file__path"
  )"

  log "Uploading $__forgejo_api__publish_package_file__name..."
  __forgejo_api__publish_package_file__uploaded="$(forgejo_upload_package_file "$__forgejo_api__publish_package_file__options")" || return 1
  if @is_true "$__forgejo_api__publish_package_file__uploaded"; then
    __forgejo_api__UPLOADED=$(( __forgejo_api__UPLOADED + 1 ))
    return 0
  fi

  log "$__forgejo_api__publish_package_file__name is already in the registry"
  __forgejo_api__PRESENT=$(( __forgejo_api__PRESENT + 1 ))
}

:<<'FUN'
Fails, naming what is missing, when the package options $1 leave the file,
its name, the package or the version empty.
FUN
__forgejo_api__package_file_complete() {
  __forgejo_api__package_file_complete__missing="$(@jq "$__forgejo_api__JQ_DIR/missing_package_fields.jq" "$1" -r)"
  if @defined "$__forgejo_api__package_file_complete__missing"; then
    error "Incomplete package file: no $__forgejo_api__package_file_complete__missing for $(@get "$1" '.filename' '<unnamed>')"
    return 1
  fi
}

:<<'FUN'
The http options for a package upload with token $1: a PUT of the file's
raw bytes.
FUN
__forgejo_api__package_http_opts() {
  @set "$(__forgejo_api__http_opts "$1")" \
    '.method'      "PUT" \
    '.upload_mode' "binary"
}

:<<'FUN'
Uploads file $2 to $1 with http options $3 and prints true, or false on a
409, the registry saying it already holds the file. Any other refusal fails
with the request's own message. The status is read after the request rather
than inside a substitution of it, since a substitution runs in a subshell
and the status would die there.
FUN
__forgejo_api__put_package_file() {
  __forgejo_api__put_package_file__err="$(mktemp)"
  if http_upload "$1" "$2" "$3" \
    > /dev/null \
    2> "$__forgejo_api__put_package_file__err"
  then
    rm -f "$__forgejo_api__put_package_file__err"
    @true
    return 0
  fi

  __forgejo_api__put_package_file__status="$(http_last_status)"
  __forgejo_api__put_package_file__stderr="$(cat "$__forgejo_api__put_package_file__err")"
  rm -f "$__forgejo_api__put_package_file__err"
  if [ "$__forgejo_api__put_package_file__status" = 409 ]; then
    @false
    return 0
  fi

  printf '%s\n' "$__forgejo_api__put_package_file__stderr" >&2
  return 1
}
