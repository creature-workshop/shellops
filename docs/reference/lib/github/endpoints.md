# lib/github/endpoints.sh (fragment)

The GitHub endpoints: the API bases, the route templates, and the builders that fill a template from an options struct.

## Private functions

- `__github__fill`
- `__github__release_endpoint`
- `__github__upload_endpoint`
- `__github__dispatch_endpoint`
- `__github__run_endpoint`
- `__github__tag_ref_endpoint`
- `__github__release_by_tag_endpoint`
- `__github__render_endpoint`
- `__github__endpoint`

## Constants and variables

### `__github__BASE` (private constant)

The API's origin.

### `__github__UPLOAD_BASE` (private constant)

The origin release assets are uploaded to.

### `__github__RELEASE_ENDPOINT` (private constant)

The releases of a repository.

### `__github__UPLOAD_ENDPOINT` (private constant)

The assets of a release, where a file is uploaded under its name.

### `__github__DISPATCH_ENDPOINT` (private constant)

Where a workflow is dispatched.

### `__github__WORKFLOW_RUNS_ENDPOINT` (private constant)

The runs of a workflow.

### `__github__RUN_ENDPOINT` (private constant)

One workflow run, by id.

### `__github__TAG_REF_ENDPOINT` (private constant)

The git ref of a tag.

### `__github__RELEASE_BY_TAG_ENDPOINT` (private constant)

The release a tag carries.

### `__github__REPO_ENDPOINT` (private constant)

One repository.

### `__github__COMMIT_ENDPOINT` (private constant)

One commit, by sha.

### `__github__COMMIT_STATUSES_ENDPOINT` (private constant)

The statuses recorded on a commit.

### `__github__ACTION_RUNS_ENDPOINT` (private constant)

A commit's Actions runs are read from the runs list filtered to it, which a
fine-grained token's Actions read covers on a private repository. The page is
sized past the largest workflow set a repository here runs on one push.

### `__github__JQ_DIR` (private constant)

The directory of this adaptor's jq programs.

### `__github__PULLS_ENDPOINT` (private constant)

The pull requests of a repository.

### `__github__PULL_ENDPOINT` (private constant)

One pull request, by number.

### `__github__PULL_REVIEWS_ENDPOINT` (private constant)

The reviews of a pull request.

### `__github__PULL_REVIEWERS_ENDPOINT` (private constant)

The reviewers requested on a pull request.

### `__github__ISSUE_ENDPOINT` (private constant)

A pull request is an issue for comments, labels and assignees.

### `__github__ISSUE_COMMENTS_ENDPOINT` (private constant)

The comments of an issue or pull request.

### `__github__ISSUE_COMMENT_ENDPOINT` (private constant)

One comment, by id, addressed repo-wide.

### `__github__ISSUE_LABELS_ENDPOINT` (private constant)

The labels on an issue or pull request.

### `__github__ISSUE_LABEL_ENDPOINT` (private constant)

One label on an issue or pull request, by name.

### `__github__LABELS_ENDPOINT` (private constant)

The labels of a repository.

### `__github__LABEL_ENDPOINT` (private constant)

GitHub addresses a label by its name, not an id.

### `__github__ORG_REPOS_ENDPOINT` (private constant)

The repositories of an organization.

### `__github__USER_ENDPOINT` (private constant)

The user the token belongs to.

### `__github__CONTENTS_ENDPOINT` (private constant)

A file's content, by path.

### `__github__PAGE_LIMIT` (private constant)

How many items one page of a list carries.

### `__github__NL` (private constant)

One newline, for joining a struct array into lines.

