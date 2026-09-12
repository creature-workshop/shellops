#!/bin/sh

:<<'DOC'
The option constructors for GitHub calls, each populated with owner/repo from manifest.json.
DOC

new_github_release_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false \
    '.token'      ""
}

new_github_upload_options() {
  @obj \
    '.owner'        "$(manifest_get org)" \
    '.repo'         "$(manifest_get repo)" \
    '.release_id'   "" \
    '.filename'     "" \
    '.filepath'     "" \
    '.token'        ""
}

new_github_dispatch_options() {
  @obj \
    '.owner'    "$(manifest_get org)" \
    '.repo'     "$(manifest_get repo)" \
    '.workflow' "" \
    '.ref'      "" \
    '.token'    ""
}

new_github_run_options() {
  @obj \
    '.owner'  "$(manifest_get org)" \
    '.repo'   "$(manifest_get repo)" \
    '.run_id' "" \
    '.token'  ""
}

new_github_repo_options() {
  @obj \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.tag'   "" \
    '.token' ""
}
