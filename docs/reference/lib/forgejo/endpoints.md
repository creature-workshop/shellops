# lib/forgejo/endpoints.sh (fragment)

The Forgejo endpoints: the API base, the route templates, and the renderer that fills a template from an options struct.

## Private functions

`__forgejo_api__render_endpoint`, `__forgejo_api__release_endpoint`, `__forgejo_api__package_file_endpoint`, `__forgejo_api__upload_endpoint`, `__forgejo_api__pull_requests_endpoint`, `__forgejo_api__pull_request_endpoint`, `__forgejo_api__comments_endpoint`, `__forgejo_api__labels_endpoint`, `__forgejo_api__label_endpoint`, `__forgejo_api__org_repos_endpoint`, `__forgejo_api__raw_file_endpoint`

## Constants and variables

### `__forgejo_api__BASE` (private constant)

The instance's canonical URL, which the run links an adaptor returns carry.
FORGEJO_API_BASE names another instance, and a site names the host it runs on.

### `__forgejo_api__ISSUE_COMMENT_ENDPOINT` (private constant)

Comments are addressed repo-wide, not under their issue, once you have the id.

### `__forgejo_api__ACTION_RUNS_ENDPOINT` (private constant)

Forgejo Actions record no commit status, so a commit's runs are read from the
runs list filtered to it. The page is sized past the largest workflow set a
repository here runs on one push.

### `__forgejo_api__GENERIC_PACKAGE_FILE_ENDPOINT` (private constant)

A generic package lives under its owner, not a repository, so the mirror of a
project need not exist for its files to be published here.

