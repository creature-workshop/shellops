# The suites with discovery strategies only their runner can answer.
#
#   input:  the resolved suites, {<suite>: {root, globs, excludes, runner,
#           discovery}}.
#
# Yields {<suite>: {runner, globs, excludes, strategies}} for the suites that
# have any, dropping the rest -- so a repo whose suites are covered by the
# resolver's own strategies does no per-area work at all.

def runner_owned:
  [ .discovery[] | select(. != "sibling" and . != "filename") ];

with_entries(.value |= { runner: .runner,
                         globs: .globs,
                         excludes: .excludes,
                         strategies: runner_owned })
| with_entries(select(.value.strategies | length > 0))
