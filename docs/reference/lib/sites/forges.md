# lib/sites/forges.sh (fragment)

What the forges site does (forges.site.op.sh beside this file): a set of
forges that show the same rung, with the clone made ready to push to each.
A candidate is staged by pushing it to each forge's candidate branch, and
proven by each forge's own run of it, waited for and recorded through
`action forge report-run`. A tag reaches the site by being pushed to each
forge, and the rung's branches there follow it.

The site is {"kind": "forges", "forges": [...]}, one entry per forge:

  remote     The name this clone reaches the forge by. origin is the remote
             every clone has; a forge naming only that needs nothing else.
  host       The forge's server. A forge with a host is one the clone has
             to be told about: its remote is pointed at
             <host>/<owner>/<repo>.git, and pushes there go as <user> with
             the token in the variable <token_env> names. A candidate runs
             on the forges with a host; the one this clone came from runs
             it as it runs any merge.
  forge      The adaptor that asks the forge about a run: gitlab, forgejo
             or github.
  owner      The repository's namespace on that forge.
  repo       The repository's name there. A copy may be named otherwise
             than the manifest names it.
  candidate  The branch the forge runs a candidate on. candidate, unless
             the forge names another.
  mirrored   true for a forge that receives its refs from another forge at
             the site. Nothing is pushed to it; it shows what that forge
             shows, and proves a candidate by its own run of what arrives.

## Private functions

`__sites__forges__stage`, `__sites__forges__push_refused`, `__sites__forges__push`, `__sites__forges__prove`, `__sites__forges__collect_verdict`, `__sites__forges__report`, `__sites__forges__flag_when`, `__sites__forges__report_run`, `__sites__forges__reach`, `__sites__forges__forge_refused`, `__sites__forges__forge`, `__sites__forges__targets_on`, `__sites__forges__target_on`, `__sites__forges__forges`, `__sites__forges__hosted`, `__sites__forges__proving`, `__sites__forges__collect_proving`, `__sites__forges__proves`, `__sites__forges__is_this_run`, `__sites__forges__pushed_to`, `__sites__forges__candidate_branch`, `__sites__forges__name`, `__sites__forges__remote`, `__sites__forges__url`, `__sites__forges__token`

## Constants and variables

### `__sites__forges__UNANSWERED` (private constant)

The verdict recorded for a forge whose run could not be waited for. The
wait timed out or the forge could not be asked, which is no answer, and so
not green.

