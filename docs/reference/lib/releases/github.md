# lib/releases/github.sh (module)

Publishing a tag's release to the GitHub mirror. The tag reaches GitHub
through a push mirror on the mirror's own clock, so the publish waits for it
before creating anything and never pushes the tag itself. The release opens
at the confidence gate, beta unless the caller says otherwise: a tag below
the gate gets no GitHub release, a prerelease at or above it gets one flagged
prerelease so "latest" stays on the stable release, and a stable tag gets the
release itself. The files the build wrote go on it with their SHA256SUMS.

Publishing the same tag twice is a no-op: a release the tag already carries
is kept and only the assets it lacks are uploaded, so a run that failed part
way through finishes on the next.

## Public functions

### `releases__release_github_options`

Default options for releases__release_publish_github, with owner and repo from
manifest.json.

  tag        the tag to publish
  owner      the GitHub repository the mirror pushes to
  repo
  artifacts  the files to upload, a struct array of paths
  outdir     the directory SHA256SUMS is written to, beside the artifacts
  gate       the channel at or above which the release opens
  body       the release notes; empty names the tag alone
  timeout    seconds to wait for the tag to reach GitHub
  interval   seconds between two looks for it
  token      the GitHub token

Usage: releases__release_github_options

### `releases__release_github_pipeline_options`

Prints the releases__release_publish_github options a tag pipeline describes: the tag
the manifest records, the files the artifacts file $1 names with SHA256SUMS
to be written beside it, a body linking the release on the canonical forge
when GitLab CI names the project, and GITHUB_TOKEN as the token. The
repository, gate and wait keep their defaults for the caller to patch. An
artifacts file that does not exist gives the release no assets, since a build
with nothing to ship writes none; one naming a missing path fails, as does a
version no tag records.

Usage: releases__release_github_pipeline_options ./dist/artifacts.json

### `releases__release_github_body`

Prints the GitHub release's body for tag $1: a link to the release on the
canonical forge when GitLab CI names the project, else nothing, which the
publish fills with the tag's name.

  CI_PROJECT_URL=https://gitlab.example/g/r releases__release_github_body v1.0.0
    ->  See the full release notes at https://gitlab.example/g/r/-/releases/v1.0.0

### `releases__release_publish_github`

Publishes the release for .tag on .owner/.repo as the module doc says:
nothing below .gate, otherwise a wait for the tag, the release found or
created, and every artifact and the SHA256SUMS not yet on it uploaded.
Fails when the tag is missing, the wait runs out, or GitHub refuses a call.

Usage: releases__release_publish_github "$(releases__release_github_options)"

## Private functions

- `__releases__github__opens`
- `__releases__github__prerelease`
- `__releases__github__release`
- `__releases__github__create_options`
- `__releases__github__artifacts_with_checksums`

