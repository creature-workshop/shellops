# lib/forgejo/endpoints.sh (fragment)

The Forgejo endpoints: the API base, the route templates, and the renderer that fills a template from an options struct.

## Private functions

- `__forgejo__render_endpoint`
- `__forgejo__release_endpoint`
- `__forgejo__package_file_endpoint`
- `__forgejo__upload_endpoint`
- `__forgejo__pull_requests_endpoint`
- `__forgejo__pull_request_endpoint`
- `__forgejo__comments_endpoint`
- `__forgejo__labels_endpoint`
- `__forgejo__label_endpoint`
- `__forgejo__org_repos_endpoint`
- `__forgejo__raw_file_endpoint`

## Constants and variables

### `__forgejo__BASE` (private constant)

The instance's canonical URL, which the run links an adaptor returns carry.
FORGEJO_API_BASE names another instance, and a site names the host it runs on.

### `__forgejo__RELEASE_ENDPOINT` (private constant)

The releases of a repository.

### `__forgejo__UPLOAD_ENDPOINT` (private constant)

The assets of a release, where a file is uploaded under its name.

### `__forgejo__PULL_REQUESTS_ENDPOINT` (private constant)

The pull requests of a repository.

### `__forgejo__PULL_REQUEST_ENDPOINT` (private constant)

One pull request, by number.

### `__forgejo__LABELS_ENDPOINT` (private constant)

The labels of a repository.

### `__forgejo__LABEL_ENDPOINT` (private constant)

One label, by id.

### `__forgejo__ISSUE_COMMENTS_ENDPOINT` (private constant)

The comments of an issue or pull request.

### `__forgejo__ISSUE_COMMENT_ENDPOINT` (private constant)

Comments are addressed repo-wide, not under their issue, once you have the id.

### `__forgejo__COMMENT_PAGE_LIMIT` (private constant)

How many comments one page of the comments list carries.

### `__forgejo__ORG_REPOS_ENDPOINT` (private constant)

The repositories of an organization.

### `__forgejo__RAW_FILE_ENDPOINT` (private constant)

A file's content, raw, by path.

### `__forgejo__GIT_COMMIT_ENDPOINT` (private constant)

One commit, by sha.

### `__forgejo__USER_ENDPOINT` (private constant)

The user the token belongs to.

### `__forgejo__COMMIT_STATUSES_ENDPOINT` (private constant)

The statuses recorded on a commit.

### `__forgejo__ACTION_RUNS_ENDPOINT` (private constant)

Forgejo Actions record no commit status, so a commit's runs are read from the
runs list filtered to it. The page is sized past the largest workflow set a
repository here runs on one push.

### `__forgejo__GENERIC_PACKAGE_FILE_ENDPOINT` (private constant)

A generic package lives under its owner, not a repository, so the mirror of a
project need not exist for its files to be published here.

### `__forgejo__JQ_DIR` (private constant)

The directory of this adaptor's jq programs.

