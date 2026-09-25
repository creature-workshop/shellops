# Reference

One page per library module, rendered from the tree `ops compile` writes; `ops docs` regenerates them.

| Module | Reach | Summary |
| --- | --- | --- |
| [`lib/agents/api.sh`](lib/agents/api.md) | module | Agents facade, the top of the agents sandwich: a registry of provider |
| [`lib/agents/base.sh`](lib/agents/base.md) | fragment | Common base for the agent adaptors, the bottom of the agents sandwich: |
| [`lib/agents/claude-cli/models.sh`](lib/agents/claude-cli/models.md) | fragment | The models a claude-cli run may name, asked of Anthropic. The Claude Code CLI |
| [`lib/agents/claude-cli/options.sh`](lib/agents/claude-cli/options.md) | fragment | The claude-cli block of the run options: the context every headless call takes |
| [`lib/agents/claude-cli/process.sh`](lib/agents/claude-cli/process.md) | fragment | What only the Claude Code CLI needs in order to be started: the session id an |
| [`lib/agents/cursor-cli/process.sh`](lib/agents/cursor-cli/process.md) | fragment | What only the Cursor CLI needs: the context the headless base runs it under, |
| [`lib/agents/cursor/http.sh`](lib/agents/cursor/http.md) | fragment | The HTTP side of the cursor adaptor: the key the run options carry, the |
| [`lib/agents/cursor/payloads.sh`](lib/agents/cursor/payloads.md) | fragment | What the cursor adaptor sends and what it hands back: the check of the |
| [`lib/agents/headless/api.sh`](lib/agents/headless/api.md) | - | *Undocumented.* |
| [`lib/agents/headless/argv.sh`](lib/agents/headless/argv.md) | fragment | Growing a CLI's argument list from the run options, one option at a time. An |
| [`lib/agents/headless/context.sh`](lib/agents/headless/context.md) | fragment | What one headless adaptor tells the base about itself, so the base can do |
| [`lib/agents/headless/options.sh`](lib/agents/headless/options.md) | fragment | The block of the run options a headless adaptor reads, and the defaults a run |
| [`lib/agents/headless/process.sh`](lib/agents/headless/process.md) | fragment | Starting a headless run's process and reading it back: the CLI goes into the |
| [`lib/agents/headless/record.sh`](lib/agents/headless/record.md) | fragment | What a caller is told about a headless run: the record of one run in the |
| [`lib/agents/headless/roles.sh`](lib/agents/headless/roles.md) | fragment | The contract roles that are the same for every headless adaptor: reading a |
| [`lib/agents/headless/state.sh`](lib/agents/headless/state.md) | fragment | Where a headless run's state lives, and what the run options say about it: |
| [`lib/agents/incident.sh`](lib/agents/incident.md) | module | The incident procedure for a failure nothing else stops on: one Linear ticket |
| [`lib/areas/api.sh`](lib/areas/api.md) | module | API for the manifest "testing" block: the explicit, nested area tree that drives |
| [`lib/areas/at_ref.sh`](lib/areas/at_ref.md) | module | The testing config as it stood at an earlier commit, read from git rather than |
| [`lib/args/api.sh`](lib/args/api.md) | module | The grammar of a command line: what shape a token in argv has, and whether a |
| [`lib/assert_exists.func.sh`](lib/assert_exists.func.md) | - | *Undocumented.* |
| [`lib/blizz/api.sh`](lib/blizz/api.md) | module | API for reading Blizz agent configuration from manifest.json. |
| [`lib/bump/api.sh`](lib/bump/api.md) | - | *Undocumented.* |
| [`lib/bump/auto_promote.sh`](lib/bump/auto_promote.md) | fragment | Auto-promotion resolution: the last rung manifest.json lets the release |
| [`lib/bump/dev_channel.sh`](lib/bump/dev_channel.md) | fragment | Dev channel resolution: the channel manifest.json declares a merge carrying no |
| [`lib/bump/labels.sh`](lib/bump/labels.md) | fragment | What a merge's labels say, before any version arithmetic reads them: whether a |
| [`lib/bump/level.sh`](lib/bump/level.md) | fragment | Which bump level a merge is owed: the level its labels ask for, capped at minor |
| [`lib/bump/next_version.sh`](lib/bump/next_version.md) | fragment | The version a merge's labels plan, worked out from the current version alone: |
| [`lib/bump/options.sh`](lib/bump/options.md) | fragment | The options struct ops git-bump hands bump__plan_bump, read as the questions a plan |
| [`lib/bump/plan.sh`](lib/bump/plan.md) | fragment | The version ops git-bump plans against the repository it runs in: |
| [`lib/bump/prerelease.sh`](lib/bump/prerelease.md) | fragment | Prerelease planning: the prerelease a merge lands on, and the ladder it climbs. |
| [`lib/bump/release.sh`](lib/bump/release.md) | fragment | Cutting a stable release: the clean version a promotion or the stable channel |
| [`lib/bump/tags.sh`](lib/bump/tags.md) | fragment | What the git tags leave free: whether a version is already tagged, the first |
| [`lib/bump/version.sh`](lib/bump/version.md) | fragment | What a plan does to the version struct lib/versions/api.sh parses for it: bump |
| [`lib/cargo/api.sh`](lib/cargo/api.md) | module | Cargo workspace and manifest management. |
| [`lib/cargo/ecosystem.sh`](lib/cargo/ecosystem.md) | fragment | What the cargo ecosystem does for a release (cargo.ecosystem.op.sh beside |
| [`lib/cargo/fixtures.sh`](lib/cargo/fixtures.md) | fragment | The on-disk cargo shapes a test needs standing up before it can assert |
| [`lib/chromedriver/api.sh`](lib/chromedriver/api.md) | module | ChromeDriver API: real Chrome on the GPU, driven over WebDriver with curl. |
| [`lib/chromedriver/frame.sh`](lib/chromedriver/frame.md) | fragment | The frame driver: chromedriver__frame takes the frames an options struct |
| [`lib/claude_code/api.sh`](lib/claude_code/api.md) | module | The Claude Code CLI, `claude`, as a pinned tool. |
| [`lib/claude_code/fixtures.sh`](lib/claude_code/fixtures.md) | fragment | Fixtures for the claude-code domain: an npm that installs the package the way |
| [`lib/compile/api.sh`](lib/compile/api.md) | module | The compile step: the type plugins git tracks under PROJ/lib, lowered to |
| [`lib/compile/tree.sh`](lib/compile/tree.md) | fragment | A library module's tree: the compiled document help and the reference render |
| [`lib/coverage/api.sh`](lib/coverage/api.md) | module | Coverage reports and gates, independent of any language or tool. |
| [`lib/csv/api.sh`](lib/csv/api.md) | module | CSV files as tables: a file read into rows, and rows written out as a file. |
| [`lib/cursor_agent/api.sh`](lib/cursor_agent/api.md) | module | The Cursor CLI, `agent`, as a pinned tool. |
| [`lib/cursor_agent/fixtures.sh`](lib/cursor_agent/fixtures.md) | fragment | Fixtures for the cursor-agent domain: a package shaped the way Cursor ships |
| [`lib/deployment/api.sh`](lib/deployment/api.md) | module | Deployment facade, shaped like the forge one (lib/forge/api.sh): |
| [`lib/ecosystems/api.sh`](lib/ecosystems/api.md) | module | The ecosystems a repository is written in, as the manifest declares them once |
| [`lib/env/api.sh`](lib/env/api.md) | module | Environment preflight API. |
| [`lib/envrc/api.sh`](lib/envrc/api.md) | module | API for getting and setting managed information in the project's environment settings |
| [`lib/fingerprint/_emit.sh`](lib/fingerprint/_emit.md) | fragment | Delivering a report's lines: stdout always, FINGERPRINT_OUT additively, so a |
| [`lib/fingerprint/_line.sh`](lib/fingerprint/_line.md) | fragment | Composing one report line: the state half taken from the environment as it |
| [`lib/fingerprint/api.sh`](lib/fingerprint/api.md) | - | *Undocumented.* |
| [`lib/fingerprint/declare.sh`](lib/fingerprint/declare.md) | fragment | The declaration surface: a module states the inputs it reads, and the chain |
| [`lib/fingerprint/probe.sh`](lib/fingerprint/probe.md) | fragment | Reading one variable as it stands: whether it is set, its value, and what |
| [`lib/fingerprint/report.sh`](lib/fingerprint/report.md) | fragment | Folding the pending declarations into a report: one line per name, each name |
| [`lib/forge/api.sh`](lib/forge/api.md) | module | Forge facade -- the top of the forge "sandwich": |
| [`lib/forge/base.sh`](lib/forge/base.md) | module | Common base for the forge adaptors (the bottom of the forge "sandwich"): |
| [`lib/forge/command_class.sh`](lib/forge/command_class.md) | fragment | Classifying the forge operations a shell command performs. |
| [`lib/forge/managed_comment.sh`](lib/forge/managed_comment.md) | module | A comment on a code review that an action owns: posted once, rewritten in place |
| [`lib/forge/stale.sh`](lib/forge/stale.md) | module | Whether the run a job belongs to is still worth finishing. |
| [`lib/forgejo/api.sh`](lib/forgejo/api.md) | module | The forgejo adaptor, importable on its own: a caller that means forgejo reaches |
| [`lib/forgejo/endpoints.sh`](lib/forgejo/endpoints.md) | fragment | The Forgejo endpoints: the API base, the route templates, and the renderer that fills a template from an options struct. |
| [`lib/forgejo/options.sh`](lib/forgejo/options.md) | fragment | How Forgejo reads a review's options: the owner, repo and number a call may leave to the manifest and the environment. |
| [`lib/forgejo/packages.sh`](lib/forgejo/packages.md) | fragment | The Forgejo generic package registry: files published under an owner by |
| [`lib/forgejo/payloads.sh`](lib/forgejo/payloads.md) | fragment | The bodies Forgejo calls send. |
| [`lib/forgejo/request.sh`](lib/forgejo/request.md) | fragment | How a Forgejo request is authorised: the token check and the headers. |
| [`lib/forgejo/review_merge_command.sh`](lib/forgejo/review_merge_command.md) | - | *Undocumented.* |
| [`lib/forks/api.sh`](lib/forks/api.md) | module | Counting the forks and program starts one command costs. |
| [`lib/git/api.sh`](lib/git/api.md) | module | Local git repository helpers: shallow fetch and diff operations, worktree |
| [`lib/git/branches.sh`](lib/git/branches.md) | module | Branches on a remote: reading where one points, and moving one to a commit |
| [`lib/git/commits.sh`](lib/git/commits.md) | module | Reading commits as git relates them: which ones a branch holds beyond |
| [`lib/git/fixtures.sh`](lib/git/fixtures.md) | fragment | The on-disk git shapes a test needs standing up before it can assert anything. |
| [`lib/git/notes.sh`](lib/git/notes.md) | module | Git notes as a store keyed by commit: writing one under a ref of its own, |
| [`lib/git/provenance.sh`](lib/git/provenance.md) | module | Whether a branch can be replaced by a commit without losing work: every |
| [`lib/git/remotes.sh`](lib/git/remotes.md) | module | Remotes beyond origin: naming one for a repository elsewhere, letting the |
| [`lib/git/tags.sh`](lib/git/tags.md) | module | Tags as refs: which ones the repository holds, which sit on a commit, whether |
| [`lib/github/actions.sh`](lib/github/actions.md) | fragment | GitHub Actions: dispatching a workflow, listing and reading its runs, and waiting on one. |
| [`lib/github/api.sh`](lib/github/api.md) | module | The github adaptor, importable on its own: a caller that means github reaches |
| [`lib/github/endpoints.sh`](lib/github/endpoints.md) | fragment | The GitHub endpoints: the API bases, the route templates, and the builders that fill a template from an options struct. |
| [`lib/github/options.sh`](lib/github/options.md) | fragment | The option constructors for GitHub calls, each on a repository the manifest names unless the caller does. |
| [`lib/github/payloads.sh`](lib/github/payloads.md) | fragment | The bodies GitHub's review and label calls send. |
| [`lib/github/releases.sh`](lib/github/releases.md) | fragment | Releases on a GitHub repository: the one a tag carries. |
| [`lib/github/request.sh`](lib/github/request.md) | fragment | How a GitHub request is authorised and shaped: the token check, the headers, and the release body. |
| [`lib/github/review_merge_command.sh`](lib/github/review_merge_command.md) | - | *Undocumented.* |
| [`lib/github/tags.sh`](lib/github/tags.md) | fragment | Tags on a GitHub repository: whether one exists, the wait for a mirrored one to |
| [`lib/gitlab/api.sh`](lib/gitlab/api.md) | module | The gitlab adaptor, importable on its own: a caller that means gitlab reaches |
| [`lib/gitlab/assignees.sh`](lib/gitlab/assignees.md) | fragment | Assigning a GitLab merge request to the people named by their usernames. |
| [`lib/gitlab/comments.sh`](lib/gitlab/comments.md) | fragment | Comments on a GitLab merge request outside the forge contract. |
| [`lib/gitlab/endpoints.sh`](lib/gitlab/endpoints.md) | fragment | The GitLab endpoints: the API and GraphQL bases, the REST route templates, and the builders that fill a template from an options struct. |
| [`lib/gitlab/labels.sh`](lib/gitlab/labels.md) | fragment | Label payloads for GitLab: the body a label is created or edited with, and the add/remove body a review's labels change through. |
| [`lib/gitlab/options.sh`](lib/gitlab/options.md) | fragment | How GitLab reads a review's options: the owner, repo and number a call may leave to the manifest and the environment. |
| [`lib/gitlab/payloads.sh`](lib/gitlab/payloads.md) | fragment | The other bodies and variables GitLab calls send: the release link type, the merged-since and branch variables, a review's update body. |
| [`lib/gitlab/project.sh`](lib/gitlab/project.md) | fragment | Which GitLab project a call addresses: the subgroup-aware project path and the encoded id REST wants, resolved from the options, CI, the origin remote or the manifest. |
| [`lib/gitlab/request.sh`](lib/gitlab/request.md) | fragment | How a GitLab request is authorised and sent: the token check, the headers, the GraphQL documents and their variables, REST pagination, and the mutation error check. |
| [`lib/gitlab/review_merge_command.sh`](lib/gitlab/review_merge_command.md) | - | *Undocumented.* |
| [`lib/gitlab/terraform_state.sh`](lib/gitlab/terraform_state.md) | module | The Terraform state GitLab manages for a project: the address an http |
| [`lib/golang/api.sh`](lib/golang/api.md) | module | The Go toolchain, and the tools built with it. |
| [`lib/google/api.sh`](lib/google/api.md) | module | Requests to Google's REST services as the service account. |
| [`lib/google/auth.sh`](lib/google/auth.md) | fragment | Bearer tokens for a Google service account. |
| [`lib/google/drive/api.sh`](lib/google/drive/api.md) | module | Drive files: create, read, update in place, update metadata, trash. |
| [`lib/google/drive/changes.sh`](lib/google/drive/changes.md) | fragment | Drive changes: what happened in a shared drive since a token was taken, |
| [`lib/google/drive/comments.sh`](lib/google/drive/comments.md) | module | Drive comments: the threads on a file, listed, read, opened, edited, |
| [`lib/google/drive/drives.sh`](lib/google/drive/drives.md) | fragment | Shared drives: the ones the account can see, listed and read, and the |
| [`lib/google/drive/export.sh`](lib/google/drive/export.md) | fragment | Drive export: a Google-type file (a Doc, a Sheet, Slides) rendered as a |
| [`lib/google/drive/folders.sh`](lib/google/drive/folders.md) | fragment | Drive folders: created, listed, renamed, moved and trashed, found or made |
| [`lib/google/drive/permissions.sh`](lib/google/drive/permissions.md) | fragment | Drive permissions: who can see or work on a file, listed, granted, |
| [`lib/google/drive/replies.sh`](lib/google/drive/replies.md) | module | Drive replies: the answers under a comment thread, listed, read, posted |
| [`lib/google/drive/revisions.sh`](lib/google/drive/revisions.md) | fragment | Drive revisions: the history a file keeps once it is updated in place, |
| [`lib/google/drive/search.sh`](lib/google/drive/search.md) | fragment | Drive search: the files that match criteria named one by one, rather than |
| [`lib/google/sheets/api.sh`](lib/google/sheets/api.md) | module | Sheets tabs: list, get, add, rename, move, hide and show, duplicate, |
| [`lib/google/sheets/cell.sh`](lib/google/sheets/cell.md) | fragment | Sheets cells: one value at one address, read, written and cleared. |
| [`lib/google/sheets/charts.sh`](lib/google/sheets/charts.md) | fragment | Sheets charts: a derived view of a range, embedded in a tab. A chart's |
| [`lib/google/sheets/conditional.sh`](lib/google/sheets/conditional.md) | fragment | Sheets conditional formats: a rule that colours cells by their value. |
| [`lib/google/sheets/csv.sh`](lib/google/sheets/csv.md) | module | Sheets tables as CSV: a whole tab replaced from a file on disk, and a tab |
| [`lib/google/sheets/dimensions.sh`](lib/google/sheets/dimensions.md) | fragment | Sheets rows and columns: things with a position and a size, inserted, |
| [`lib/google/sheets/filters.sh`](lib/google/sheets/filters.md) | fragment | Sheets filters: the view a person gets when they open a tab. |
| [`lib/google/sheets/formatting.sh`](lib/google/sheets/formatting.md) | fragment | Sheets cell formatting: how a range looks, set from named options and |
| [`lib/google/sheets/named.sh`](lib/google/sheets/named.md) | fragment | Sheets named ranges: a range with a name, so a caller addresses Targets |
| [`lib/google/sheets/pivots.sh`](lib/google/sheets/pivots.md) | fragment | Sheets pivot tables: a summary of a range, written into the cell it |
| [`lib/google/sheets/protected.sh`](lib/google/sheets/protected.md) | fragment | Sheets protected ranges: a range with a lock, listed, set and lifted. |
| [`lib/google/sheets/ranges.sh`](lib/google/sheets/ranges.md) | fragment | Sheets ranges: the cells an A1 range names, read, written, appended to |
| [`lib/google/sheets/sort.sh`](lib/google/sheets/sort.md) | fragment | Sheets sorting: the rows of a range put in order once, by one column or |
| [`lib/google/sheets/spec.sh`](lib/google/sheets/spec.md) | - | *Undocumented.* |
| [`lib/google/sheets/spreadsheet.sh`](lib/google/sheets/spreadsheet.md) | fragment | Sheets spreadsheets: the file as the Sheets API sees it, created with |
| [`lib/google/sheets/validation.sh`](lib/google/sheets/validation.md) | fragment | Sheets data validation: what the cells of a range accept, and the |
| [`lib/graphql/api.sh`](lib/graphql/api.md) | module | GraphQL request primitives with error handling and cursor-based pagination. |
| [`lib/hats/api.sh`](lib/hats/api.md) | module | Hats: which lane owns a piece of work. A hat is a creature-workshop concept, not |
| [`lib/homebrew/api.sh`](lib/homebrew/api.md) | module | Homebrew formula generation and tap management. |
| [`lib/homebrew/tap.sh`](lib/homebrew/tap.md) | fragment | The homebrew-tap target (declared in homebrew-tap.target.op.sh beside this |
| [`lib/http/api.sh`](lib/http/api.md) | module | HTTP request primitives with retry and status-code classification. |
| [`lib/import.api.sh`](lib/import.api.md) | - | *Undocumented.* |
| [`lib/kinds/api.sh`](lib/kinds/api.md) | module | Plugin kinds: what every kind of plugin shares, so a kind is its name, its |
| [`lib/kinds/lower.sh`](lib/kinds/lower.md) | module | Lowering a structural contract to the plain functions a load reads (api.sh |
| [`lib/labels/api.sh`](lib/labels/api.md) | module | API for label taxonomy: merging org-wide base labels with per-repo extensions. |
| [`lib/labels/apply.sh`](lib/labels/apply.md) | module | Area-label reconciler -- area/* label management for merge requests. |
| [`lib/language/api.sh`](lib/language/api.md) | module | What language a file is written in, judged from its name and, failing that, |
| [`lib/likec4/api.sh`](lib/likec4/api.md) | module | Figures drawn as LikeC4 views, exported to images beside their sources. |
| [`lib/likec4/fixtures.sh`](lib/likec4/fixtures.md) | fragment | The on-disk shapes a test of the LikeC4 module needs: a project directory |
| [`lib/likec4/stand_in_cli.fixture.sh`](lib/likec4/stand_in_cli.fixture.md) | - | *Undocumented.* |
| [`lib/linear/api.sh`](lib/linear/api.md) | module | Linear API client for issue queries, label management, and workflow operations. |
| [`lib/linear/links.sh`](lib/linear/links.md) | module | Showing Linear references to a reader: the panel a bot posts listing them, and |
| [`lib/linear/mentions.sh`](lib/linear/mentions.md) | module | Which Linear issues a code review names, and what Linear knows about them. |
| [`lib/linear/refs.sh`](lib/linear/refs.md) | module | Reading Linear issue references out of author-written prose: which issues a |
| [`lib/lint/_private_file.sh`](lib/lint/_private_file.md) | fragment | A file imported only by its own module is named with a leading _. |
| [`lib/lint/api.sh`](lib/lint/api.md) | module | API for linting and formatting checks. |
| [`lib/lint/banners/api.sh`](lib/lint/banners/api.md) | module | Enforcement for the banners-mean-split rule: a banner comment marks a section |
| [`lib/lint/checks.sh`](lib/lint/checks.md) | fragment | Finds and loads every lint check. |
| [`lib/lint/classify.sh`](lib/lint/classify.md) | fragment | What one file is, for the linter: its language (shell, awk, jq or markdown), |
| [`lib/lint/comments/api.sh`](lib/lint/comments/api.md) | module | Enforcement for the shape of comments: where documentation lives, how much of it |
| [`lib/lint/config.sh`](lib/lint/config.md) | fragment | The repository's lint settings: $PROJ/lint.json. |
| [`lib/lint/decisions/api.sh`](lib/lint/decisions/api.md) | module | Enforcement for a repository's decision records, the numbered markdown files |
| [`lib/lint/decisions/fixtures.sh`](lib/lint/decisions/fixtures.md) | fragment | The on-disk shapes a test of the decision-record checks needs: a repository |
| [`lib/lint/decisions/form.sh`](lib/lint/decisions/form.md) | fragment | The one-page form of a decision record, for a repository that asks for it. |
| [`lib/lint/discovery.sh`](lib/lint/discovery.md) | fragment | Which files a lint run looks at. |
| [`lib/lint/private_name.sh`](lib/lint/private_name.md) | module | A private name in a library file is fully qualified: a function or a |
| [`lib/lint/public_name.sh`](lib/lint/public_name.md) | module | A public name in a library file begins with that file's module path. |
| [`lib/lint/registry.sh`](lib/lint/registry.md) | fragment | The list of lint checks, and how a check gets onto it. |
| [`lib/lint/run.sh`](lib/lint/run.md) | module | Running the checks over a listing of files. |
| [`lib/lint/templates/api.sh`](lib/lint/templates/api.md) | module | Three lint checks on a catalog's CI component templates: |
| [`lib/log/api.sh`](lib/log/api.md) | module | API for logging output to stderr. |
| [`lib/manifest/api.sh`](lib/manifest/api.md) | module | API for getting and setting info in the project manifest. |
| [`lib/markdown/api.sh`](lib/markdown/api.md) | - | *Undocumented.* |
| [`lib/node/api.sh`](lib/node/api.md) | module | Node.js project automation API. |
| [`lib/node/packages.sh`](lib/node/packages.md) | fragment | npm packages as ops.lock tools, for the npm channel. |
| [`lib/opx/api.sh`](lib/opx/api.md) | fragment | OPX as a data format: a JSON value stored as an OPX document and read back. |
| [`lib/opx/seed.sh`](lib/opx/seed.md) | module | The seed an owner's OPX ids are drawn from. `ops compile` mints it once and |
| [`lib/os/api.sh`](lib/os/api.md) | module | Operating-system path helpers: what exists on disk, and where. |
| [`lib/pandoc/api.sh`](lib/pandoc/api.md) | module | Document conversion with pandoc. |
| [`lib/pandoc/fixtures.sh`](lib/pandoc/fixtures.md) | fragment | Fixtures for the pandoc domain: a markdown document with front matter, and a |
| [`lib/path/api.sh`](lib/path/api.md) | module | Questions about where a path sits, answered from its text alone: nothing here |
| [`lib/process/api.sh`](lib/process/api.md) | module | Processes on this host: whether one is still there to be signalled. |
| [`lib/process/memory_cap.sh`](lib/process/memory_cap.md) | module | A per-process memory cap for the commands the git hooks, the CI jobs and the |
| [`lib/profile/api.sh`](lib/profile/api.md) | module | Profilers: what one command costs, measured by whichever profiler is named. |
| [`lib/promotion/api.sh`](lib/promotion/api.md) | module | Promotion ladders: which rungs a repository's tags climb, what a tag at each |
| [`lib/reference/api.sh`](lib/reference/api.md) | module | The reference: one markdown page per library module, rendered from the tree |
| [`lib/releases/api.sh`](lib/releases/api.md) | module | API for generating release notes from git history and code-review metadata. |
| [`lib/releases/candidate.sh`](lib/releases/candidate.md) | module | A rung is earned before its tag is minted (ADR 000025). Before a promotion |
| [`lib/releases/files.sh`](lib/releases/files.md) | module | The files a release rewrites: the project manifest and every version file the |
| [`lib/releases/fixtures.sh`](lib/releases/fixtures.md) | fragment | The on-disk release shapes a test needs standing up before it can assert |
| [`lib/releases/github.sh`](lib/releases/github.md) | module | Publishing a tag's release to the GitHub mirror. The tag reaches GitHub |
| [`lib/releases/github_assets.sh`](lib/releases/github_assets.md) | fragment | Uploading a build's files onto a GitHub release: only the ones the release |
| [`lib/releases/hop.sh`](lib/releases/hop.md) | module | The climb a dev tag's own pipeline makes (ADRs 000033 and 000034). A merge's |
| [`lib/releases/notes.sh`](lib/releases/notes.md) | module | The release notes for a span of history: every code review a commit in the |
| [`lib/releases/orphans.sh`](lib/releases/orphans.md) | module | Telling an orphaned tag from a release. A release above dev is recorded on a |
| [`lib/releases/prepare.sh`](lib/releases/prepare.md) | module | Preparing a release on the default branch, and publishing it: the version |
| [`lib/releases/reach.sh`](lib/releases/reach.md) | module | On release, a deployment site is reached. Given a site and a version, this |
| [`lib/releases/record.sh`](lib/releases/record.md) | fragment | The version record as a reader finds it on the line. The release job's commit |
| [`lib/releases/tap.sh`](lib/releases/tap.md) | module | Publishing a tag's Homebrew formula from a pipeline with no ladder: the tag |
| [`lib/rust/api.sh`](lib/rust/api.md) | module | The Rust module, importable on its own: a caller reaches every rust_<op> from |
| [`lib/rust/fuzz.sh`](lib/rust/fuzz.md) | fragment | Fuzzing a Rust project with cargo-fuzz on the nightly toolchain: checking that |
| [`lib/rust/tools.sh`](lib/rust/tools.md) | module | Asserting that provisioned Rust tooling is present. |
| [`lib/rustup/api.sh`](lib/rustup/api.md) | module | Where the Rust toolchain lives and how it gets there: the cargo and rustup |
| [`lib/self/api.sh`](lib/self/api.md) | module | shellops self-management API. |
| [`lib/self/assert.sh`](lib/self/assert.md) | module | Asserting that ops.lock-provisioned tools are present. |
| [`lib/self/bundle.sh`](lib/self/bundle.md) | module | The compiled bundle: an owner's compiled tree as one POSIX shell program, |
| [`lib/shell_rc/api.sh`](lib/shell_rc/api.md) | module | API for managing persistent shell rc files. |
| [`lib/sites/api.sh`](lib/sites/api.md) | module | Deployment sites: the places a promotion ladder puts a version. A ladder |
| [`lib/sites/forges.sh`](lib/sites/forges.md) | fragment | What the forges site does (forges.site.op.sh beside this file): a set of |
| [`lib/string/api.sh`](lib/string/api.md) | - | *Undocumented.* |
| [`lib/structs/api.sh`](lib/structs/api.md) | module | The structs API: structured-object helpers for POSIX shell. |
| [`lib/structs/awk/backend.sh`](lib/structs/awk/backend.md) | fragment | The awk backend: the structs verbs ops install needs, with no jq behind them. |
| [`lib/structs/enum.sh`](lib/structs/enum.md) | fragment | Enums: a closed set of words declared once as constants. @enum binds one |
| [`lib/structs/lint/api.sh`](lib/structs/lint/api.md) | module | Enforcement for the structs API boundary: the backend's representation must not |
| [`lib/structs/type.sh`](lib/structs/type.md) | fragment | Types: a struct scalar is a plugin of kind type (lib/kinds/api.sh says how a |
| [`lib/system_packages/api.sh`](lib/system_packages/api.md) | module | Installs and removes system packages on whatever machine this runs on, across |
| [`lib/system_packages/config.sh`](lib/system_packages/config.md) | fragment | What the installer knows about each package manager and each distro: for apt, |
| [`lib/system_packages/detect.sh`](lib/system_packages/detect.md) | fragment | Which distro this shell runs on and which package managers it can reach. |
| [`lib/system_packages/fallback.sh`](lib/system_packages/fallback.md) | fragment | Which manager a package is installed from when the preferred one does not carry |
| [`lib/system_packages/operations.sh`](lib/system_packages/operations.md) | fragment | Runs one manager's own commands over one package: whether that manager carries |
| [`lib/system_packages/placeholders.sh`](lib/system_packages/placeholders.md) | fragment | Fills the machine's own details into a third-party repo's URLs. Each repo setup |
| [`lib/system_packages/repo_apt.sh`](lib/system_packages/repo_apt.md) | fragment | Sets up a third-party apt repository. It installs the repository's signing key |
| [`lib/system_packages/repo_brew.sh`](lib/system_packages/repo_brew.md) | fragment | Sets up a third-party brew repository by tapping it. A repo config that names |
| [`lib/system_packages/repo_dnf.sh`](lib/system_packages/repo_dnf.md) | fragment | Sets up a third-party dnf repository, two ways. A config naming a .repo file |
| [`lib/system_packages/repo_pacman.sh`](lib/system_packages/repo_pacman.md) | fragment | Sets up a third-party pacman repository. It receives and locally signs the |
| [`lib/tarball/api.sh`](lib/tarball/api.md) | module | Language-agnostic release artifact packaging. |
| [`lib/targets/api.sh`](lib/targets/api.md) | module | Targets: the things a promoted commit is put on. A ladder (lib/promotion/ |
| [`lib/targets/forge-branch.sh`](lib/targets/forge-branch.md) | fragment | What the forge-branch target does (forge-branch.target.op.sh beside this |
| [`lib/tectonic/api.sh`](lib/tectonic/api.md) | module | LaTeX compiled to PDF with Tectonic. |
| [`lib/tectonic/fixtures.sh`](lib/tectonic/fixtures.md) | fragment | Fixtures for the tectonic domain: a LaTeX document, a real file under |
| [`lib/terraform/api.sh`](lib/terraform/api.md) | module | Running terraform over a directory of configuration: whether the binary is |
| [`lib/testing/adapter.sh`](lib/testing/adapter.md) | module | Adapter registry and contract -- the only TIA layer allowed to know a framework, |
| [`lib/testing/api.sh`](lib/testing/api.md) | module | Test Impact Analysis (TIA) facade -- the single entry point for the testing |
| [`lib/testing/binary.sh`](lib/testing/binary.md) | module | Resolving the binary a test framework runner executes. |
| [`lib/testing/dispatch.sh`](lib/testing/dispatch.md) | module | Label-driven impacted-test dispatch for Test Impact Analysis (TIA). |
| [`lib/testing/escapes.sh`](lib/testing/escapes.md) | module | Would-be escapes: the failing tests a selection would have skipped, whether it |
| [`lib/testing/frameworks.sh`](lib/testing/frameworks.md) | module | Finds and loads every test framework runner. |
| [`lib/testing/frameworks/llvm_cov/harness.sh`](lib/testing/frameworks/llvm_cov/harness.md) | fragment | The harness that drives the tests under coverage, cargo test or nextest, and |
| [`lib/testing/frameworks/llvm_cov/report.sh`](lib/testing/frameworks/llvm_cov/report.md) | fragment | Where a cargo-llvm-cov run of a suite leaves its export, for the run that |
| [`lib/testing/frameworks/llvm_cov/run.sh`](lib/testing/frameworks/llvm_cov/run.md) | fragment | Making a cargo-llvm-cov run for a suite: the selection in the harness's own |
| [`lib/testing/frameworks/nextest/report.sh`](lib/testing/frameworks/nextest/report.md) | module | What a nextest run of a suite leaves behind: the profile it runs under, the |
| [`lib/testing/frameworks/nextest/run.sh`](lib/testing/frameworks/nextest/run.md) | module | Making a nextest run for a suite: the arguments every run takes, and the cargo |
| [`lib/testing/frameworks/nextest/selection.sh`](lib/testing/frameworks/nextest/selection.md) | module | Narrowing a nextest run to the packages cargo's selection picked: the whole |
| [`lib/testing/frameworks/rust_doctest/report.sh`](lib/testing/frameworks/rust_doctest/report.md) | fragment | What a doctest run of a suite leaves behind: the report directory, the JUnit |
| [`lib/testing/frameworks/rust_doctest/run.sh`](lib/testing/frameworks/rust_doctest/run.md) | fragment | Making a doctest run for a suite: the cargo arguments it takes and the |
| [`lib/testing/imports/api.sh`](lib/testing/imports/api.md) | module | The import graph of a project: which tracked file loads which, read from the |
| [`lib/testing/imports/cargo/manifests.sh`](lib/testing/imports/cargo/manifests.md) | fragment | Reading the crates a Cargo manifest depends on, from the manifest alone. |
| [`lib/testing/imports/providers.sh`](lib/testing/imports/providers.md) | fragment | Finds and loads every import provider. |
| [`lib/testing/imports/registry.sh`](lib/testing/imports/registry.md) | fragment | The import providers, one per language, and how a provider gets in. |
| [`lib/testing/imports/shell/scan.sh`](lib/testing/imports/shell/scan.md) | module | Reading the files a shell file loads, as the shell reads them: the reader the |
| [`lib/testing/metrics/aggregate.sh`](lib/testing/metrics/aggregate.md) | fragment | Reading a directory of records and aggregating them into the rollout numbers. |
| [`lib/testing/metrics/api.sh`](lib/testing/metrics/api.md) | - | *Undocumented.* |
| [`lib/testing/metrics/collect.sh`](lib/testing/metrics/collect.md) | fragment | Collecting the records other pipelines wrote into this one's metrics directory, |
| [`lib/testing/metrics/display.sh`](lib/testing/metrics/display.md) | fragment | The one spelling of the rollout numbers, shared by the terminal report and the |
| [`lib/testing/metrics/fixtures.sh`](lib/testing/metrics/fixtures.md) | fragment | Test fixtures for the metrics module: records built the way the module builds |
| [`lib/testing/metrics/location.sh`](lib/testing/metrics/location.md) | fragment | Where a run's record lives: the directory it is written to and read from, and |
| [`lib/testing/metrics/observation.sh`](lib/testing/metrics/observation.md) | fragment | What a run observes about itself: when it began, and one row per suite it |
| [`lib/testing/metrics/record.sh`](lib/testing/metrics/record.md) | fragment | Assembling a run's record out of its context, its decision, and its suite rows, |
| [`lib/testing/metrics/schema.sh`](lib/testing/metrics/schema.md) | fragment | The record shape, and the two places it is enforced: on write, because a |
| [`lib/testing/metrics/verdict.sh`](lib/testing/metrics/verdict.md) | fragment | Writing the escape check's verdict into the record of the run it judged. |
| [`lib/testing/resolver.sh`](lib/testing/resolver.md) | module | Pure, framework-agnostic core of Test Impact Analysis (TIA). |
| [`lib/testing/scorecard/api.sh`](lib/testing/scorecard/api.md) | module | Readiness reporting for impact-based test selection. |
| [`lib/testing/scorecard/gate.sh`](lib/testing/scorecard/gate.md) | module | The scorecard's verdict, and the exit status a CI job carries it as. |
| [`lib/testing/scorecard/summary.sh`](lib/testing/scorecard/summary.md) | module | The scorecard as the short markdown a comment carries. |
| [`lib/testing/selectors/api.sh`](lib/testing/selectors/api.md) | module | Selectors: the plugins that answer "for these changed files, which tests", |
| [`lib/testing/trace/_observation.sh`](lib/testing/trace/_observation.md) | fragment | Reading a trace back as the observation a test leaves: the tracked files it |
| [`lib/testing/trace/_tracer.sh`](lib/testing/trace/_tracer.md) | fragment | Recording which files a command touches by watching its processes: strace |
| [`lib/testing/trace/api.sh`](lib/testing/trace/api.md) | module | The trace: which files a test touches, watched at the process level rather |
| [`lib/testing/trace/audit.sh`](lib/testing/trace/audit.md) | module | Auditing the static selection against the trace map: every file a test was |
| [`lib/testing/trace/location.sh`](lib/testing/trace/location.md) | module | Where the trace map lives: in git, as a note on the commit it was recorded |
| [`lib/testing/trace/map.sh`](lib/testing/trace/map.md) | fragment | The trace map: every test of every file-keyed suite run one file at a time |
| [`lib/time/api.sh`](lib/time/api.md) | module | API for date/time values. |
| [`lib/toml/api.sh`](lib/toml/api.md) | module | Section-aware TOML read/write primitives. |
| [`lib/toolchain/api.sh`](lib/toolchain/api.md) | module | The toolchain: the tools a project's ops.lock files pin, and what one of |
| [`lib/toolchain/channel.sh`](lib/toolchain/channel.md) | module | The channel kind: how ops install provisions a tool, chosen by the channel |
| [`lib/toolchain/fixtures.sh`](lib/toolchain/fixtures.md) | fragment | Fixtures for the toolchain domain: a tool's library, lib/<tool>/api.sh under |
| [`lib/toolchain/tool.sh`](lib/toolchain/tool.md) | module | The tool kind: a tool ops install provisions through a plugin of its own, |
| [`lib/tui/api.sh`](lib/tui/api.md) | module | Tables for a terminal, in the shape tokei prints: a heavy rule, a header |
| [`lib/vercel/api.sh`](lib/vercel/api.md) | module | Vercel deployment adaptor. |
| [`lib/versions/api.sh`](lib/versions/api.md) | module | API for working with semver versions and git tags. |
| [`lib/violet/api.sh`](lib/violet/api.md) | module | Violet legibility linter automation API. |
| [`lib/xplat/api.sh`](lib/xplat/api.md) | module | Cross-platform helpers: anything that needs to vary by OS, architecture, or |
| [`lib/zigbuild/api.sh`](lib/zigbuild/api.md) | module | Cross-compilation API built on Zig and cargo-zigbuild. |
