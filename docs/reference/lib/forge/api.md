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

  options="$(@set "$(forge__new_release_options)" '.tag_name' "v1.2.3" ...)"
  forge__create_release "$options"

## Public functions

### `forge__selected`

Returns the currently selected forge: "gitlab" or "forgejo".

Reads SHELLOPS_FORGE, defaulting to "gitlab". The value is lowercased so
callers can set it loosely (FORGEJO, GitLab, ...).

Usage: forge__selected

### `forge__is`

Prints the struct boolean for whether the selected forge is <name>.

Usage:
  if @is_true "$(forge__is gitlab)"; then ... fi

### `forge__token_env_name`

Returns the canonical name of the env var holding the API admin token
for the selected forge. CLIs use this to print a helpful error when the
token is missing.

The name (FORGE_ADMIN_TOKEN) is stable regardless of which forge is active
-- only the secret value behind it differs per environment, so workflow
YAMLs wire one name.

Usage: forge__token_env_name

### `forge__pr_token_env_name`

Returns the env var holding the bot token used for code-review-context
operations. The name (FORGE_PR_TOKEN) is stable regardless of which forge
is active; only the secret value differs per environment.

Usage: forge__pr_token_env_name

### `forge__resolve_token`

The API token to authenticate with: FORGE_PR_TOKEN, then FORGE_ADMIN_TOKEN.
Prints nothing when neither is set, leaving the caller to decide whether that
is fatal.

Usage: forge__resolve_token

### `forge__require_token`

The API token to authenticate with, failing with the names that would supply one
when there is none. For a caller that cannot do its work unauthenticated.

Usage: forge__require_token

### `forge__adaptor_ids`

Prints the registered adaptor names, one per line.

Usage: forge__adaptor_ids

### `forge__adaptor_registered`

Prints true when $1 names a registered adaptor, false otherwise.

Usage: forge__adaptor_registered gitlab

### `forge__adaptor_loaded`

Prints true when adaptor $1's functions are in the process, whoever put them
there: this loader, or a caller that imported the adaptor's file itself. Every
adaptor defines <name>_api_base, and nothing else redefines it, so it is the
mark.

Usage: forge__adaptor_loaded gitlab

### `forge__load_adaptor`

Brings adaptor $1's functions into the process, once. A name the registry
does not hold fails listing the names it does.

Usage: forge__load_adaptor forgejo

### `forge__api_base`

forge_<op> dispatches to <forge>_<op> on the adaptor the call selects.

### `forge__token_env`

*Undocumented.*

### `forge__create_release`

*Undocumented.*

### `forge__upload_artifact`

*Undocumented.*

### `forge__get_review`

*Undocumented.*

### `forge__create_review`

*Undocumented.*

### `forge__update_review`

*Undocumented.*

### `forge__list_comments`

*Undocumented.*

### `forge__create_comment`

*Undocumented.*

### `forge__list_review_comments`

*Undocumented.*

### `forge__create_review_comment`

*Undocumented.*

### `forge__update_review_comment`

*Undocumented.*

### `forge__delete_review_comment`

*Undocumented.*

### `forge__list_labels`

*Undocumented.*

### `forge__create_label`

*Undocumented.*

### `forge__edit_label`

*Undocumented.*

### `forge__list_org_repos`

*Undocumented.*

### `forge__get_raw_file`

*Undocumented.*

### `forge__run_status`

*Undocumented.*

### `forge__create_commit_status`

*Undocumented.*

### `forge__current_user`

*Undocumented.*

### `forge__merged_reviews_since`

*Undocumented.*

### `forge__default_branch`

*Undocumented.*

### `forge__code_review_refs`

*Undocumented.*

### `forge__current_review`

*Undocumented.*

### `forge__review_labels`

*Undocumented.*

### `forge__reconcile_review_labels`

*Undocumented.*

### `forge__comment_is_reply`

*Undocumented.*

### `forge__pushed_range`

*Undocumented.*

### `forge__request_review`

*Undocumented.*

### `forge__reviews_awaiting_author`

*Undocumented.*

### `forge__mention`

*Undocumented.*

### `forge__review_ref`

*Undocumented.*

### `forge__review_for_branch`

*Undocumented.*

### `forge__review_pipeline`

*Undocumented.*

### `forge__download_job_artifacts`

*Undocumented.*

### `forge__no_run_push_options`

*Undocumented.*

### `forge__current_run`

*Undocumented.*

### `forge__branch_head`

*Undocumented.*

### `forge__running_runs`

*Undocumented.*

### `forge__cancel_run`

*Undocumented.*

### `forge__unpack_job_artifacts`

Downloads the artifacts archive job $2 kept and unpacks it into directory $3,
over whatever earlier archives left there; unzip is what opens it.

  $1 forge options   $2 job id   $3 directory

### `forge__token_env_for`

Returns the name of the env var holding the token to ask forge $1 with. A run
is on one forge and may ask another about the same commit, so the name depends
on which forge is being addressed: the forge the run is on answers to
FORGE_ADMIN_TOKEN, one name every workflow wires whichever forge it is on, and
a forge asked by name answers to the name its own adaptor declares.

  forge__token_env_for github   ->  GITHUB_TOKEN
  forge__token_env_for gitlab   ->  FORGE_ADMIN_TOKEN  (with SHELLOPS_FORGE=gitlab)
  forge__token_env_for forgejo  ->  FORGEJO_TOKEN      (with SHELLOPS_FORGE=gitlab)

Usage: forge__token_env_for github

### `forge__token_for`

Returns the token to ask forge $1 with, read from the env var $2 names or,
when $2 is empty, from the one forge__token_env_for gives. Returns nothing,
noting which name was empty, when that variable is unset: a public repository
answers unauthenticated, so the caller decides whether that is fatal.

Usage: forge__token_for github "$ARG_TOKEN_ENV"

### `forge__review_url`

Prints the page a reader opens code review $1 at, under whichever key the
backend spells it, and nothing for a review that names no page.

  forge__review_url '{"iid": 7, "webUrl": "https://gl/-/merge_requests/7"}'  ->  https://gl/-/merge_requests/7

Usage: forge__review_url "$review"

### `forge__code_review_description`

Prints a code review's title and body, one per line.

A review that cannot be read prints nothing rather than failing. A commit can
name a code review that has since been deleted, or one on a host the token
cannot reach, and that is a gap in what is legible rather than a broken run.

Usage: forge__code_review_description "$options" "$number"

### `forge__code_review_comments`

Prints a code review's comments, as a struct array of comment objects.

Whole objects rather than bodies, because a body is not all a reader needs:
forge__comment_authored_body has to ask the backend whether the comment is a
reply, which only the object can answer.

A review that cannot be read prints an empty array, for the reason given in
forge__code_review_description.

Usage: forge__code_review_comments "$options" "$number"

### `forge__comment_authored_body`

Prints the words a comment's author actually wrote, dropping the quotation a
reply opens with: those are the words of whoever wrote them first, and
crediting them to the replier misleads anything reading a comment for what it
declares.

Whether a comment is a reply is the forge's question; what a quotation looks
like is markdown's, and identical everywhere. Outside a reply the quotation is
deliberate, so it stays.

Usage: forge__comment_authored_body "$comment"

### `forge__review_in_context`

Prints the number of the code review this run is for: the one the environment
already carries, or else the one the forge reports for this pipeline. Nothing
outside a code-review pipeline.

Usage: forge__review_in_context

### `forge__comment_token`

Prints the token an action comments and labels with: the review bot's, falling
back to the admin token where no bot identity is configured. Nothing when
neither is set.

Usage: forge__comment_token

### `forge__hand_back_reviews`

Hands every code review awaiting its author back to the reviewers who asked for
changes, then prints the records it acted on -- shaped as
forge__reviews_awaiting_author returns them -- so a caller can report what
happened without repeating the lookup.

Usage: forge__hand_back_reviews "$review_options"

### `forge__wait_for_run`

Waits until the forge the options name has finished running the commit .sha,
and prints the outcome as {state, url}: .state is a forge__OUTCOME word,
"none" when the forge ran nothing on it. A forge that does not hold the commit yet has
not finished running it, so a mirror's delay is inside the wait like a
queued run is. The wait is bounded by .timeout_seconds; running out fails the call
and says how far the forge had got.

Usage: outcome="$(forge__wait_for_run "$run_options")"

## Private functions

- `__forge__print_id`
- `__forge__id_eq`
- `__forge__forge_of`
- `__forge__dispatch`
- `__forge__hand_back_review`
- `__forge__request_review_from`
- `__forge__how_far`
- `__forge__run_settled`

## Constants and variables

### `__forge__DEFAULT_FORGE` (private constant)

The backend a run talks to when SHELLOPS_FORGE names none. Named once so the
fingerprint declaration below reports the default this module actually applies
rather than a copy of it that can drift.

### `__forge__ADAPTOR_IDS` (private constant)

The adaptors shellops ships, by the name a call selects one with; each lives
under lib/<name>/, entered through its api.sh, and defines the <name>_<op>
functions once its contract has loaded.

### `__forge__LIB` (private constant)

The directory the adaptors are loaded from, fixed at load so a caller that
points SHELLOPS_DIR elsewhere afterwards still gets the adaptors this facade came with.

