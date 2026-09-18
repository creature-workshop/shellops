# lib/github/endpoints.sh (fragment)

The GitHub endpoints: the API bases, the route templates, and the builders that fill a template from an options struct.

## Private functions

`__github_api__fill`, `__github_api__release_endpoint`, `__github_api__upload_endpoint`, `__github_api__dispatch_endpoint`, `__github_api__run_endpoint`, `__github_api__tag_ref_endpoint`, `__github_api__release_by_tag_endpoint`, `__github_api__render_endpoint`, `__github_api__endpoint`

## Constants and variables

### `__github_api__ACTION_RUNS_ENDPOINT` (private constant)

A commit's Actions runs are read from the runs list filtered to it, which a
fine-grained token's Actions read covers on a private repository. The page is
sized past the largest workflow set a repository here runs on one push.

### `__github_api__ISSUE_ENDPOINT` (private constant)

A pull request is an issue for comments, labels and assignees.

### `__github_api__LABEL_ENDPOINT` (private constant)

GitHub addresses a label by its name, not an id.

