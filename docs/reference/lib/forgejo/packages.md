# lib/forgejo/packages.sh (fragment)

The Forgejo generic package registry: files published under an owner by
package name and version, reachable at a plain URL, which is what a Homebrew
formula for a dev or alpha build points at.

## Public functions

### `forgejo__new_package_options`

Default options for a generic package file, with the owner from
manifest.json.

Usage: forgejo__new_package_options

### `forgejo__publish_package_files`

Publishes every file the struct array $2 names into the package the options
$1 describe, each under its base name, and prints how many went up and how
many the registry already held. Fails on the first upload the registry
refuses.

  forgejo__publish_package_files "$options" '["./dist/a.tar.gz"]'  ->  {"uploaded":1,"present":0}

### `forgejo__upload_package_file`

Uploads the file .filepath as .filename into the generic package .package
at .version under .owner, and prints true. Prints false when the registry
already holds a file of that name at that version, which Forgejo refuses
with a 409 and a rerun takes as done. Any other refusal fails with the
request's own message.

Usage: forgejo__upload_package_file "$package_options"

## Private functions

- `__forgejo__publish_package_file`
- `__forgejo__package_file_complete`
- `__forgejo__package_http_opts`
- `__forgejo__put_package_file`

## Constants and variables

### `__forgejo__UPLOADED` (private constant)

How many files the last forgejo__publish_package_files uploaded.

### `__forgejo__PRESENT` (private constant)

How many files the last forgejo__publish_package_files found in the registry already.

