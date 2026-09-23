# lib/homebrew/tap.sh (fragment)

The homebrew-tap target (declared in homebrew-tap.target.op.sh beside this
file): a Homebrew tap that gets the release's formula when a rung is reached.

A stable release writes the plain formula, a prerelease the -pre one, so
`brew install tool` gives the stable version and `brew install tool-pre` the
latest candidate. Which rungs reach the tap is the ladder's to say.

The formula downloads from the tag's GitHub release unless the target names
another base, and carries the sums of the tarballs in the build's output
directory. The push authenticates with FORGE_ADMIN_TOKEN.

## Private functions

- `__homebrew__tap__reach`
- `__homebrew__tap__tag_at`
- `__homebrew__tap__formula_name`
- `__homebrew__tap__formula_rb`
- `__homebrew__tap__metadata`
- `__homebrew__tap__asset_url`
- `__homebrew__tap__push`
- `__homebrew__tap__clone_url`

