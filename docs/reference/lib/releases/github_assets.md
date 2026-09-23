# lib/releases/github_assets.sh (fragment)

Uploading a build's files onto a GitHub release: only the ones the release
does not already carry, so a second run uploads nothing and a run that failed
part way through finishes on the next, and a count of both kinds for the
publish to report.

## Public functions

### `releases__release_github_upload_missing`

Uploads every file in the struct array $3 that release $2 does not already
carry as an asset of the same name, with the publish options $1, and prints
how many went up and how many were there. Fails on the first upload GitHub
refuses.

  releases__release_github_upload_missing "$options" "$release" '["./dist/a.tar.gz"]'  ->  {"uploaded":1,"present":0}

## Private functions

- `__releases__github_assets__upload_one`
- `__releases__github_assets__name_is`

## Constants and variables

### `__releases__github_assets__UPLOADED` (private constant)

How many files the last releases__release_github_upload_missing uploaded.

### `__releases__github_assets__PRESENT` (private constant)

How many files the last releases__release_github_upload_missing found on the release already.

