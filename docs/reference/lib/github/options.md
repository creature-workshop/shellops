# lib/github/options.sh (fragment)

The option constructors for GitHub calls, each on a repository the manifest names unless the caller does.

## Public functions

### `github__new_github_release_options`

Prints the options for creating a release on $1/$2.

Usage: github__new_github_release_options [owner] [repo]

### `github__new_github_upload_options`

Prints the options for uploading a release asset on $1/$2.

Usage: github__new_github_upload_options [owner] [repo]

### `github__new_github_dispatch_options`

Prints the options for dispatching a workflow on $1/$2.

Usage: github__new_github_dispatch_options [owner] [repo]

### `github__new_github_run_options`

Prints the options for reading a workflow run on $1/$2.

Usage: github__new_github_run_options [owner] [repo]

### `github__new_github_repo_options`

Prints the options for a tag on $1/$2.

Usage: github__new_github_repo_options [owner] [repo]

## Private functions

- `__github__repository_options`
- `__github__normalize_review_options`

