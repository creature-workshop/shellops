# lib/forge/api.sh (module)

Forge facade -- the top of the forge "sandwich":

  lib/forge/api.sh        facade  -- forge_* dispatchers + selector (here)
  lib/{forgejo,gitlab}/   adaptor -- <forge>_* implementations
  lib/forge/base.sh       base    -- shared contract + option shapes

A registry of named adaptors with a selection and verb dispatch (ADRs 000003
to 000005). The facade imports the common base and no adaptor: an adaptor is
loaded the first time a call reaches it, so every forge shellops knows is
addressable from one process. Downstream callers never name a backend unless
they mean to:

  - forge_new_*_options (from the base): release / upload / review /
    label / org / run option constructors.
  - forge_<op> (defined below): each dispatches to <forge>_<op> on the
    adaptor the call selects.
  - composites (defined below, after the dispatchers): assembled from the
    forge_<op> dispatchers rather than forwarded, so each has one definition
    that reads the same on every forge. They live here rather than in a
    caller because "the text of a code review" and "the words a comment's
    author wrote" are forge concepts, wanted by everything that reads
    author-written text.

Which adaptor a call reaches has two sources, in order: the .forge key of an
options struct passed as the call's first argument names one for that call, a
promotion on one forge asking another about the same commit; otherwise
SHELLOPS_FORGE names the forge the run is on, gitlab when unset. A call whose
first argument is not a struct, a username or a commit message, always takes
the environment's forge.

Adaptors: gitlab, forgejo, and github. GitHub is not a forge a run is on, so
it is never the environment's selection; it is asked by name, and answers the
ops it implements (releases, uploads, runs). A call for an op it lacks fails
naming the op.

Usage:
  source "$SHELLOPS_DIR/.envrc"
  import "$SHELLOPS_DIR/lib/forge/api.sh"

  options="$(@set "$(forge_new_release_options)" '.tag_name' "v1.2.3" ...)"
  forge_create_release "$options"

## Public functions

### `forge_selected`

Returns the currently selected forge: "gitlab" or "forgejo".

Reads SHELLOPS_FORGE, defaulting to "gitlab". The value is lowercased so
callers can set it loosely (FORGEJO, GitLab, ...).

Usage: forge_selected

### `forge_is`

Prints the struct boolean for whether the selected forge is <name>.

Usage:
  if @is_true "$(forge_is gitlab)"; then ... fi

### `forge_token_env_name`

Returns the canonical name of the env var holding the API admin token
for the selected forge. CLIs use this to print a helpful error when the
token is missing.

The name (FORGE_ADMIN_TOKEN) is stable regardless of which forge is active
-- only the secret value behind it differs per environment, so workflow
YAMLs wire one name.

Usage: forge_token_env_name

### `forge_pr_token_env_name`

Returns the env var holding the bot token used for code-review-context
operations. The name (FORGE_PR_TOKEN) is stable regardless of which forge
is active; only the secret value differs per environment.

Usage: forge_pr_token_env_name

### `forge_resolve_token`

The API token to authenticate with: FORGE_PR_TOKEN, then FORGE_ADMIN_TOKEN.
Prints nothing when neither is set, leaving the caller to decide whether that
is fatal.

Usage: forge_resolve_token

### `forge_require_token`

The API token to authenticate with, failing with the names that would supply one
when there is none. For a caller that cannot do its work unauthenticated.

Usage: forge_require_token

### `forge_adaptor_ids`

Prints the registered adaptor names, one per line.

Usage: forge_adaptor_ids

### `forge_adaptor_registered`

Prints true when $1 names a registered adaptor, false otherwise.

Usage: forge_adaptor_registered gitlab

### `forge_adaptor_loaded`

Prints true when adaptor $1's functions are in the process, whoever put them
there: this loader, or a caller that imported the adaptor's file itself. Every
adaptor defines <name>_api_base, and nothing else redefines it, so it is the
mark.

Usage: forge_adaptor_loaded gitlab

### `forge_load_adaptor`

Brings adaptor $1's functions into the process, once. A name the registry
does not hold fails listing the names it does.

Usage: forge_load_adaptor forgejo

### `forge_api_base`

forge_<op> dispatches to <forge>_<op> on the adaptor the call selects.

### `forge_token_env`

*Undocumented.*

### `forge_create_release`

*Undocumented.*

### `forge_upload_artifact`

*Undocumented.*

### `forge_get_review`

*Undocumented.*

### `forge_create_review`

*Undocumented.*

### `forge_update_review`

*Undocumented.*

### `forge_list_comments`

*Undocumented.*

### `forge_create_comment`

*Undocumented.*

### `forge_list_review_comments`

*Undocumented.*

### `forge_create_review_comment`

*Undocumented.*

### `forge_update_review_comment`

*Undocumented.*

### `forge_delete_review_comment`

*Undocumented.*

### `forge_list_labels`

*Undocumented.*

### `forge_create_label`

*Undocumented.*

### `forge_edit_label`

*Undocumented.*

### `forge_list_org_repos`

*Undocumented.*

### `forge_get_raw_file`

*Undocumented.*

### `forge_run_status`

*Undocumented.*

### `forge_create_commit_status`

*Undocumented.*

### `forge_current_user`

*Undocumented.*

### `forge_merged_reviews_since`

*Undocumented.*

### `forge_default_branch`

*Undocumented.*

### `forge_code_review_refs`

*Undocumented.*

### `forge_current_review`

*Undocumented.*

### `forge_review_labels`

*Undocumented.*

### `forge_reconcile_review_labels`

*Undocumented.*

### `forge_comment_is_reply`

*Undocumented.*

### `forge_pushed_range`

*Undocumented.*

### `forge_request_review`

*Undocumented.*

### `forge_reviews_awaiting_author`

*Undocumented.*

### `forge_mention`

*Undocumented.*

### `forge_review_ref`

*Undocumented.*

### `forge_review_for_branch`

*Undocumented.*

### `forge_review_pipeline`

*Undocumented.*

### `forge_download_job_artifacts`

*Undocumented.*

### `forge_no_run_push_options`

*Undocumented.*

### `forge_current_run`

*Undocumented.*

### `forge_branch_head`

*Undocumented.*

### `forge_running_runs`

*Undocumented.*

### `forge_cancel_run`

*Undocumented.*

### `forge_unpack_job_artifacts`

Downloads the artifacts archive job $2 kept and unpacks it into directory $3,
over whatever earlier archives left there; unzip is what opens it.

  $1 forge options   $2 job id   $3 directory

### `forge_token_env_for`

Returns the name of the env var holding the token to ask forge $1 with. A run
is on one forge and may ask another about the same commit, so the name depends
on which forge is being addressed: the forge the run is on answers to
FORGE_ADMIN_TOKEN, one name every workflow wires whichever forge it is on, and
a forge asked by name answers to the name its own adaptor declares.

  forge_token_env_for github   ->  GITHUB_TOKEN
  forge_token_env_for gitlab   ->  FORGE_ADMIN_TOKEN  (with SHELLOPS_FORGE=gitlab)
  forge_token_env_for forgejo  ->  FORGEJO_TOKEN      (with SHELLOPS_FORGE=gitlab)

Usage: forge_token_env_for github

### `forge_token_for`

Returns the token to ask forge $1 with, read from the env var $2 names or,
when $2 is empty, from the one forge_token_env_for gives. Returns nothing,
noting which name was empty, when that variable is unset: a public repository
answers unauthenticated, so the caller decides whether that is fatal.

Usage: forge_token_for github "$ARG_TOKEN_ENV"

### `forge_review_url`

Prints the page a reader opens code review $1 at, under whichever key the
backend spells it, and nothing for a review that names no page.

  forge_review_url '{"iid": 7, "webUrl": "https://gl/-/merge_requests/7"}'  ->  https://gl/-/merge_requests/7

Usage: forge_review_url "$review"

### `forge_code_review_description`

Prints a code review's title and body, one per line.

A review that cannot be read prints nothing rather than failing. A commit can
name a code review that has since been deleted, or one on a host the token
cannot reach, and that is a gap in what is legible rather than a broken run.

Usage: forge_code_review_description "$options" "$number"

### `forge_code_review_comments`

Prints a code review's comments, as a struct array of comment objects.

Whole objects rather than bodies, because a body is not all a reader needs:
forge_comment_authored_body has to ask the backend whether the comment is a
reply, which only the object can answer.

A review that cannot be read prints an empty array, for the reason given in
forge_code_review_description.

Usage: forge_code_review_comments "$options" "$number"

### `forge_comment_authored_body`

Prints the words a comment's author actually wrote, dropping the quotation a
reply opens with: those are the words of whoever wrote them first, and
crediting them to the replier misleads anything reading a comment for what it
declares.

Whether a comment is a reply is the forge's question; what a quotation looks
like is markdown's, and identical everywhere. Outside a reply the quotation is
deliberate, so it stays.

Usage: forge_comment_authored_body "$comment"

### `forge_review_in_context`

Prints the number of the code review this run is for: the one the environment
already carries, or else the one the forge reports for this pipeline. Nothing
outside a code-review pipeline.

Usage: forge_review_in_context

### `forge_comment_token`

Prints the token an action comments and labels with: the review bot's, falling
back to the admin token where no bot identity is configured. Nothing when
neither is set.

Usage: forge_comment_token

### `forge_hand_back_reviews`

Hands every code review awaiting its author back to the reviewers who asked for
changes, then prints the records it acted on -- shaped as
forge_reviews_awaiting_author returns them -- so a caller can report what
happened without repeating the lookup.

Usage: forge_hand_back_reviews "$review_options"

### `forge_wait_for_run`

Waits until the forge the options name has finished running the commit .sha,
and prints the outcome as {state, url}: .state is a forge__OUTCOME word,
"none" when the forge ran nothing on it. A forge that does not hold the commit yet has
not finished running it, so a mirror's delay is inside the wait like a
queued run is. The wait is bounded by .timeout_seconds; running out fails the call
and says how far the forge had got.

Usage: outcome="$(forge_wait_for_run "$run_options")"

## Private functions

`__forge_api__print_id`, `__forge_api__id_eq`, `__forge_api__forge_of`, `__forge_api__dispatch`, `__forge_api__hand_back_review`, `__forge_api__request_review_from`, `__forge_api__how_far`, `__forge_api__run_settled`

## Constants and variables

### `__forge_api__DEFAULT_FORGE` (private constant)

The backend a run talks to when SHELLOPS_FORGE names none. Named once so the
fingerprint declaration below reports the default this module actually applies
rather than a copy of it that can drift.

### `__forge_api__ADAPTOR_IDS` (private constant)

The adaptors shellops ships, by the name a call selects one with; each lives
under lib/<name>/, entered through its api.sh, and defines the <name>_<op>
functions once its contract has loaded.

### `__forge_api__LIB` (private constant)

The directory the adaptors are loaded from, fixed at load so a caller that
points SHELLOPS_DIR elsewhere afterwards still gets the adaptors this facade came with.

