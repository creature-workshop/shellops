# lib/github/endpoints.sh (fragment)

The GitHub endpoints: the API bases, the route templates, and the builders that fill a template from an options struct.

## Private functions

`__github_api__fill`, `__github_api__release_endpoint`, `__github_api__upload_endpoint`, `__github_api__dispatch_endpoint`, `__github_api__run_endpoint`, `__github_api__tag_ref_endpoint`, `__github_api__release_by_tag_endpoint`, `__github_api__render_endpoint`, `__github_api__endpoint`

## Constants and variables

### `__github_api__BASE` (private constant)

The API's origin.

### `__github_api__UPLOAD_BASE` (private constant)

The origin release assets are uploaded to.

### `__github_api__RELEASE_ENDPOINT` (private constant)

The releases of a repository.

### `__github_api__UPLOAD_ENDPOINT` (private constant)

The assets of a release, where a file is uploaded under its name.

### `__github_api__DISPATCH_ENDPOINT` (private constant)

Where a workflow is dispatched.

### `__github_api__WORKFLOW_RUNS_ENDPOINT` (private constant)

The runs of a workflow.

### `__github_api__RUN_ENDPOINT` (private constant)

One workflow run, by id.

### `__github_api__TAG_REF_ENDPOINT` (private constant)

The git ref of a tag.

### `__github_api__RELEASE_BY_TAG_ENDPOINT` (private constant)

The release a tag carries.

### `__github_api__REPO_ENDPOINT` (private constant)

One repository.

### `__github_api__COMMIT_ENDPOINT` (private constant)

One commit, by sha.

### `__github_api__COMMIT_STATUSES_ENDPOINT` (private constant)

The statuses recorded on a commit.

### `__github_api__ACTION_RUNS_ENDPOINT` (private constant)

A commit's Actions runs are read from the runs list filtered to it, which a
fine-grained token's Actions read covers on a private repository. The page is
sized past the largest workflow set a repository here runs on one push.

### `__github_api__JQ_DIR` (private constant)

The directory of this adaptor's jq programs.

### `__github_api__PULLS_ENDPOINT` (private constant)

The pull requests of a repository.

### `__github_api__PULL_ENDPOINT` (private constant)

One pull request, by number.

### `__github_api__PULL_REVIEWS_ENDPOINT` (private constant)

The reviews of a pull request.

### `__github_api__PULL_REVIEWERS_ENDPOINT` (private constant)

The reviewers requested on a pull request.

### `__github_api__ISSUE_ENDPOINT` (private constant)

A pull request is an issue for comments, labels and assignees.

### `__github_api__ISSUE_COMMENTS_ENDPOINT` (private constant)

The comments of an issue or pull request.

### `__github_api__ISSUE_COMMENT_ENDPOINT` (private constant)

One comment, by id, addressed repo-wide.

### `__github_api__ISSUE_LABELS_ENDPOINT` (private constant)

The labels on an issue or pull request.

### `__github_api__ISSUE_LABEL_ENDPOINT` (private constant)

One label on an issue or pull request, by name.

### `__github_api__LABELS_ENDPOINT` (private constant)

The labels of a repository.

### `__github_api__LABEL_ENDPOINT` (private constant)

GitHub addresses a label by its name, not an id.

### `__github_api__ORG_REPOS_ENDPOINT` (private constant)

The repositories of an organization.

### `__github_api__USER_ENDPOINT` (private constant)

The user the token belongs to.

### `__github_api__CONTENTS_ENDPOINT` (private constant)

A file's content, by path.

### `__github_api__PAGE_LIMIT` (private constant)

How many items one page of a list carries.

### `__github_api__NL` (private constant)

One newline, for joining a struct array into lines.

