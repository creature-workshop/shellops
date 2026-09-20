# lib/forgejo/endpoints.sh (fragment)

The Forgejo endpoints: the API base, the route templates, and the renderer that fills a template from an options struct.

## Private functions

`__forgejo_api__render_endpoint`, `__forgejo_api__release_endpoint`, `__forgejo_api__package_file_endpoint`, `__forgejo_api__upload_endpoint`, `__forgejo_api__pull_requests_endpoint`, `__forgejo_api__pull_request_endpoint`, `__forgejo_api__comments_endpoint`, `__forgejo_api__labels_endpoint`, `__forgejo_api__label_endpoint`, `__forgejo_api__org_repos_endpoint`, `__forgejo_api__raw_file_endpoint`

## Constants and variables

### `__forgejo_api__BASE` (private constant)

The instance's canonical URL, which the run links an adaptor returns carry.
FORGEJO_API_BASE names another instance, and a site names the host it runs on.

### `__forgejo_api__RELEASE_ENDPOINT` (private constant)

The releases of a repository.

### `__forgejo_api__UPLOAD_ENDPOINT` (private constant)

The assets of a release, where a file is uploaded under its name.

### `__forgejo_api__PULL_REQUESTS_ENDPOINT` (private constant)

The pull requests of a repository.

### `__forgejo_api__PULL_REQUEST_ENDPOINT` (private constant)

One pull request, by number.

### `__forgejo_api__LABELS_ENDPOINT` (private constant)

The labels of a repository.

### `__forgejo_api__LABEL_ENDPOINT` (private constant)

One label, by id.

### `__forgejo_api__ISSUE_COMMENTS_ENDPOINT` (private constant)

The comments of an issue or pull request.

### `__forgejo_api__ISSUE_COMMENT_ENDPOINT` (private constant)

Comments are addressed repo-wide, not under their issue, once you have the id.

### `__forgejo_api__COMMENT_PAGE_LIMIT` (private constant)

How many comments one page of the comments list carries.

### `__forgejo_api__ORG_REPOS_ENDPOINT` (private constant)

The repositories of an organization.

### `__forgejo_api__RAW_FILE_ENDPOINT` (private constant)

A file's content, raw, by path.

### `__forgejo_api__GIT_COMMIT_ENDPOINT` (private constant)

One commit, by sha.

### `__forgejo_api__USER_ENDPOINT` (private constant)

The user the token belongs to.

### `__forgejo_api__COMMIT_STATUSES_ENDPOINT` (private constant)

The statuses recorded on a commit.

### `__forgejo_api__ACTION_RUNS_ENDPOINT` (private constant)

Forgejo Actions record no commit status, so a commit's runs are read from the
runs list filtered to it. The page is sized past the largest workflow set a
repository here runs on one push.

### `__forgejo_api__GENERIC_PACKAGE_FILE_ENDPOINT` (private constant)

A generic package lives under its owner, not a repository, so the mirror of a
project need not exist for its files to be published here.

### `__forgejo_api__JQ_DIR` (private constant)

The directory of this adaptor's jq programs.

