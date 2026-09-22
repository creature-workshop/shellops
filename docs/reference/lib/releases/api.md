# lib/releases/api.sh (module)

API for generating release notes from git history and code-review metadata.
Reads .forgejo/releases.json to determine grouping and formatting.
Falls back to shellops's default config if the consumer doesn't provide one.

## Public functions

### `releases__load_release_config`

*Undocumented.*

### `releases__fetch_review_metadata`

Fetches code-review metadata from the forge for each commit that references
a review number.

Usage: releases__fetch_review_metadata "\$commits_json" "\$token"

  commits_json: JSON array of {hash, message, review_number} from versions__list_commits
  token: forge API token

  Returns a JSON array of {review_number, title, author, labels} objects.

### `releases__fetch_review`

*Undocumented.*

### `releases__group_prs`

Groups review entries by the priority-ordered groups defined in releases.json.

Usage: releases__group_prs "\$prs_json"

  First matching group wins (top-to-bottom priority).
  Labels that placed the review into a group are stripped from inline display.
  PRs with skip labels are excluded entirely.

  Returns a JSON object keyed by group header, each value an array of entries:
    {
      "Impact": [{"title":"...","review_number":"1","author":"...","labels":[...],"inline_labels":[...]}],
      "Development": [],
      ...
    }

### `releases__create_empty_groups`

*Undocumented.*

### `releases__find_matching_group`

*Undocumented.*

### `releases__get_inline_labels`

Returns the PR's labels minus those used for grouping or skipping.
These are displayed inline in the release note bullet point.

Usage: releases__get_inline_labels "\$pr_labels" "\$matched_labels" "\$skip_labels"

  Given pr_labels=["breaking","godot","skip-changelog"],
        matched_labels=["breaking"], skip_labels=["skip-changelog"]
  Returns: ["godot"]

### `releases__should_skip_pr`

Prints the struct boolean for whether a PR's labels <pr_labels> share an
element with <skip_labels>.

Usage: if @is_true "$(releases__should_skip_pr "$pr_labels" "$skip_labels")"; then ... fi

### `releases__build_release_doc`

Builds a markdown document (JSON array of lines) from grouped review entries.

Usage: releases__build_release_doc "\$grouped_json" "\$date_string"

  grouped_json: output of releases__group_prs
  date_string: formatted release date

  Returns a JSON array suitable for markdown__render.

### `releases__format_bullet`

*Undocumented.*

## Private functions

- `__releases__classify_pr`
- `__releases__add_empty_bucket`
- `__releases__has_matching_labels`
- `__releases__render_group`
- `__releases__render_bullet`

