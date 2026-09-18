#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/git/remotes.sh" \
  "$SHELLOPS_DIR/lib/targets/api.sh"

: <<'DOC'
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
DOC

__sites__forges__CANDIDATE="candidate"

# The verdict recorded for a forge whose run could not be waited for. The
# wait timed out or the forge could not be asked, which is no answer, and so
# not green.
__sites__forges__UNANSWERED="unanswered"

: <<'DOC'
Stages <sha> at the site <site>, named <name>: pushed to the candidate
branch of each forge with a host, in order. A refused push stops the pushes
after it. Non-zero when any push was refused.

Usage: __sites__forges__stage <name> <site> <sha>
DOC
__sites__forges__stage() {
  __sites__forges__stage__hosted="$(__sites__forges__hosted "$2")"

  if @empty "$__sites__forges__stage__hosted"; then
    log "Nothing to stage at ${1}: no forge there has a host."
    return 0
  fi

  __sites__forges__stage__refused="$(@any __sites__forges__push_refused "$__sites__forges__stage__hosted" "$3" "$1")"

  @is_false "$__sites__forges__stage__refused"
}

: <<'DOC'
True when pushing <sha> to the wrapped <forge>'s candidate branch was
refused, false when it went through: __sites__forges__push the other way
up, so a walk over the forges stops at the first refusal.

  $1 forge   $2 sha   $3 name
DOC
__sites__forges__push_refused() {
  ! __sites__forges__push "$1" "$2" "$3"
}

: <<'DOC'
Pushes <sha> to the candidate branch of <forge>, at the site named <name>.
The branch is a forge-branch target on the remote the clone is readied
with: created when the forge has none yet, force-moved when it has one,
left alone when it is there already. Non-zero when the clone cannot be
readied or the move is refused.

Usage: __sites__forges__push <forge> <sha> <name>
DOC
__sites__forges__push() {
  __sites__forges__push__remote="$(__sites__forges__remote "$1")" || return 1
  __sites__forges__push__branch="$(__sites__forges__candidate_branch "$1")"
  __sites__forges__push__target="$(@obj \
    '.kind'   forge-branch \
    '.remote' "$__sites__forges__push__remote" \
    '.branch' "$__sites__forges__push__branch"
  )"

  log "Pushing ${2} to ${__sites__forges__push__branch} on $(__sites__forges__name "$1") (${__sites__forges__push__remote}), at the ${3} deployment site."
  targets_reach "$__sites__forges__push__target" "$2"
}

: <<'DOC'
Prints the verdicts of the site <site>, named <name>, on <sha>: one per
forge that runs a candidate, as {name, state, url}, each forge's run waited
for and recorded on the commit at the forge this clone came from. A forge
whose run could not be waited for answers unanswered. Empty when no forge
there runs one.

  __sites__forges__prove staging "$site" abc123
    ->  [{"name": "gitlab", "state": "success", "url": "https://gitlab.com/.../pipelines/1"}, ...]

Usage: __sites__forges__prove <name> <site> <sha>
DOC
__sites__forges__prove() {
  @reduce __sites__forges__collect_verdict "$(__sites__forges__proving "$2")" "$(@arr)" "$3" "$1"
}

: <<'DOC'
@reduce callback: <acc> with the verdict of the wrapped <forge>'s run of
<sha> appended, the forge at the site named <name>.

  $1 acc   $2 forge   $3 sha   $4 name
DOC
__sites__forges__collect_verdict() {
  __sites__forges__collect_verdict__state="$__sites__forges__UNANSWERED"
  __sites__forges__collect_verdict__url=""

  if __sites__forges__collect_verdict__outcome="$(__sites__forges__report "$4" "$2" "$3")"; then
    __sites__forges__collect_verdict__state="$(@get "$__sites__forges__collect_verdict__outcome" '.state' "$__sites__forges__UNANSWERED")"
    __sites__forges__collect_verdict__url="$(@get "$__sites__forges__collect_verdict__outcome" '.url' '')"
  fi

  @push "$1" "$(@obj \
    '.name'  "$(__sites__forges__name "$2")" \
    '.state' "$__sites__forges__collect_verdict__state" \
    '.url'   "$__sites__forges__collect_verdict__url"
  )"
}

: <<'DOC'
Waits for <forge>'s run of <sha> and records it on the commit at the forge
this clone came from, through `action forge report-run`, under the site
named <name>; prints the outcome it answers with ({state, url}). Non-zero
when the wait itself failed.

A forge names its owner, repo, host and token variable only when it has a
host; the action is handed the ones the forge carries and defaults the
rest to this repository's own, as a mirrored forge wants.

Usage: __sites__forges__report <name> <forge> <sha>
DOC
__sites__forges__report() {
  __sites__forges__report__name="$1"
  __sites__forges__report__sha="$3"
  @let "$2" __sites__forges__report__ forge owner repo host token_env

  __sites__forges__report__flags="$(@arr)"
  __sites__forges__report__flags="$(__sites__forges__flag_when "$__sites__forges__report__flags" --owner "$__sites__forges__report__owner")"
  __sites__forges__report__flags="$(__sites__forges__flag_when "$__sites__forges__report__flags" --repo "$__sites__forges__report__repo")"
  __sites__forges__report__flags="$(__sites__forges__flag_when "$__sites__forges__report__flags" --host "$__sites__forges__report__host")"
  __sites__forges__report__flags="$(__sites__forges__flag_when "$__sites__forges__report__flags" --token-env "$__sites__forges__report__token_env")"

  @apply __sites__forges__report_run \
    --site "$__sites__forges__report__name" \
    --forge "$__sites__forges__report__forge" \
    --sha "$__sites__forges__report__sha" \
    "$__sites__forges__report__flags"
  __sites__forges__report__status=$?

  @unlet __sites__forges__report__ forge owner repo host token_env
  return "$__sites__forges__report__status"
}

: <<'DOC'
Prints the flag array <flags> with <flag> and <value> appended when <value>
is defined, and unchanged when it is empty.

  __sites__forges__flag_when '[]' --owner ''        ->  []
  __sites__forges__flag_when '[]' --owner ksoft     ->  ["--owner", "ksoft"]

Usage: __sites__forges__flag_when <flags> <flag> <value>
DOC
__sites__forges__flag_when() {
  __sites__forges__flag_when__flags="$1"
  if @defined "$3"; then
    __sites__forges__flag_when__flags="$(@push "$__sites__forges__flag_when__flags" "$2")"
    __sites__forges__flag_when__flags="$(@push "$__sites__forges__flag_when__flags" "$3")"
  fi
  printf '%s\n' "$__sites__forges__flag_when__flags"
}

: <<'DOC'
Runs `action forge report-run` with the flags given; the one seam between
the site and the action.
DOC
__sites__forges__report_run() {
  "$SHELLOPS_DIR/action" forge report-run "$@"
}

: <<'DOC'
Reaches the site <site>, named <name>, with <commit>, which <tag> records:
on each forge in order, the tag is pushed first, then each of <targets> is
reached on that forge's remote. A mirrored forge is left alone. A refused
target stops the targets after it; a refused forge stops the forges after
it. Non-zero when a forge refuses the tag or a target is refused.

Usage: __sites__forges__reach <name> <site> <tag> <commit> <targets>
DOC
__sites__forges__reach() {
  __sites__forges__reach__refused="$(@any __sites__forges__forge_refused \
    "$(__sites__forges__forges "$2")" \
    "$3" \
    "$4" \
    "$5"
  )"

  @is_false "$__sites__forges__reach__refused"
}

: <<'DOC'
True when the wrapped <forge> refused <tag> or one of <targets> at <commit>,
false when all went through: __sites__forges__forge the other way up, so a
walk over the forges stops at the first refusal.

  $1 forge   $2 tag   $3 commit   $4 targets
DOC
__sites__forges__forge_refused() {
  ! __sites__forges__forge "$1" "$2" "$3" "$4"
}

: <<'DOC'
Reaches <targets> on <forge>. A mirrored forge follows another, so nothing
is done for it. Otherwise the clone is readied for the forge, <tag> is
pushed there, and each target is reached on the forge's remote with
<commit>. Non-zero when the clone cannot be readied, the forge refuses the
tag, or a target is refused.

Usage: __sites__forges__forge <forge> <tag> <commit> <targets>
DOC
__sites__forges__forge() {
  __sites__forges__forge__name="$(__sites__forges__name "$1")"

  if @is_false "$(__sites__forges__pushed_to "$1")"; then
    log "${__sites__forges__forge__name} is mirrored; it shows what the forge it follows shows."
    return 0
  fi

  __sites__forges__forge__remote="$(__sites__forges__remote "$1")" || return 1

  if ! git_push_tag "$__sites__forges__forge__remote" "$2"; then
    error "site: ${__sites__forges__forge__name} (${__sites__forges__forge__remote}) refused the tag ${2}."
    return 1
  fi
  log "Pushed ${2} to ${__sites__forges__forge__name} (${__sites__forges__forge__remote})."

  targets_reach_all "$(__sites__forges__targets_on "$4" "$__sites__forges__forge__remote")" "$3"
}

: <<'DOC'
Prints <targets> with each one's remote set to <remote>, the forge they are
reached on.

  __sites__forges__targets_on '[{"kind": "forge-branch", "branch": "main"}]' staging-github
    ->  [{"kind": "forge-branch", "branch": "main", "remote": "staging-github"}]
DOC
__sites__forges__targets_on() {
  @map __sites__forges__target_on "$1" "$2"
}

: <<'DOC'
@map callback: the target <element> on <remote>.

  $1 element   $2 remote
DOC
__sites__forges__target_on() {
  @set "$1" '.remote' "$2"
}

: <<'DOC'
Prints the forges of <site>, a struct array in the order the ladder wrote
them, empty for a site that declares none.

  __sites__forges__forges '{"kind": "forges", "forges": [{"remote": "origin"}]}'  ->  [{"remote": "origin"}]

Usage: __sites__forges__forges <site>
DOC
__sites__forges__forges() {
  @get "$1" '.forges' "$(@arr)"
}

: <<'DOC'
Prints the forges of <site> that have a host, the ones a candidate runs on.

Usage: __sites__forges__hosted <site>
DOC
__sites__forges__hosted() {
  @filter "$(__sites__forges__forges "$1")" '(.host // "") != ""'
}

: <<'DOC'
Prints the forges of <site> whose own run proves a candidate: every forge but
the one this run is on, whose run of the commit is the pipeline this is.

Usage: __sites__forges__proving <site>
DOC
__sites__forges__proving() {
  @reduce __sites__forges__collect_proving "$(__sites__forges__forges "$1")" "$(@arr)"
}

: <<'DOC'
@reduce callback: <acc> with the wrapped <forge> appended when its own run
proves a candidate.

  $1 acc   $2 forge
DOC
__sites__forges__collect_proving() {
  if @is_true "$(__sites__forges__proves "$2")"; then
    @push "$1" "$2"
  else
    printf '%s\n' "$1"
  fi
}

: <<'DOC'
Prints true when <forge>'s own run proves a candidate, false for the forge
this run is on: one naming no host, whose adaptor is the run's own or left
unnamed, since a forge elsewhere names where it is.

  <SHELLOPS_FORGE=gitlab>  __sites__forges__proves '{"remote": "origin"}'                             ->  false
  <SHELLOPS_FORGE=gitlab>  __sites__forges__proves '{"forge": "gitlab", "remote": "origin"}'          ->  false
  <SHELLOPS_FORGE=gitlab>  __sites__forges__proves '{"forge": "forgejo", "mirrored": true}'           ->  true
  <SHELLOPS_FORGE=gitlab>  __sites__forges__proves '{"forge": "gitlab", "host": "https://gitlab.com"}'  ->  true

Usage: __sites__forges__proves <forge>
DOC
__sites__forges__proves() {
  @fails __sites__forges__is_this_run "$1"
}

: <<'DOC'
Succeeds when <forge> is the one this run is on: it names no host, and its
adaptor is the run's own or left unnamed. Fails otherwise. The command
__sites__forges__proves wraps.

Usage: __sites__forges__is_this_run <forge>
DOC
__sites__forges__is_this_run() {
  __sites__forges__is_this_run__adaptor="$(@get "$1" '.forge' '')"

  ! @defined "$(@get "$1" '.host' '')" \
    && { ! @defined "$__sites__forges__is_this_run__adaptor" || [ "$__sites__forges__is_this_run__adaptor" = "$(forge_selected)" ]; }
}

: <<'DOC'
Prints true when a release pushes to <forge>, false for one marked mirrored.

Usage: __sites__forges__pushed_to <forge>
DOC
__sites__forges__pushed_to() {
  @not "$(@get "$1" '.mirrored' "$(@false)")"
}

: <<'DOC'
Prints the branch <forge> runs a candidate on: the one it names, or
candidate.

  __sites__forges__candidate_branch '{"remote": "origin"}'                         ->  candidate
  __sites__forges__candidate_branch '{"remote": "elsewhere", "candidate": "next"}'  ->  next

Usage: __sites__forges__candidate_branch <forge>
DOC
__sites__forges__candidate_branch() {
  @get "$1" '.candidate' "$__sites__forges__CANDIDATE"
}

: <<'DOC'
Prints the name a reader knows <forge> by: its adaptor's name, or its remote
for a forge naming no adaptor.

  __sites__forges__name '{"forge": "github", "remote": "staging-github"}'  ->  github
  __sites__forges__name '{"remote": "origin"}'                             ->  origin

Usage: __sites__forges__name <forge>
DOC
__sites__forges__name() {
  __sites__forges__name__forge="$(@get "$1" '.forge' '')"

  if @defined "$__sites__forges__name__forge"; then
    printf '%s\n' "$__sites__forges__name__forge"
  else
    @get "$1" '.remote' ''
  fi
}

: <<'DOC'
Prints the remote this clone reaches <forge> by, with the clone ready to
push there. A forge naming only a remote is reached as it is. A forge naming
a host has its remote pointed at the repository on that host, and the host
authorized with the token its variable holds. Fails when the forge names no
remote, or names a token variable that is unset.

  __sites__forges__remote '{"remote": "origin"}'  ->  origin
  __sites__forges__remote '{"remote": "staging-github", "host": "https://github.com", "owner": "creature-workshop", "repo": "shellops-staging", "user": "x-access-token", "token_env": "GITHUB_PROMOTION_TOKEN"}'
    ->  staging-github, pointed at https://github.com/creature-workshop/shellops-staging.git

Usage: __sites__forges__remote <forge>
DOC
__sites__forges__remote() {
  __sites__forges__remote__remote="$(@get "$1" '.remote' '')"
  __sites__forges__remote__host="$(@get "$1" '.host' '')"

  if ! @defined "$__sites__forges__remote__remote"; then
    error "site: a forge names the remote this clone reaches it by, and this one does not: $1"
    return 1
  fi

  if @defined "$__sites__forges__remote__host"; then
    __sites__forges__remote__token="$(__sites__forges__token "$1")" || return 1
    git_remote_set "$__sites__forges__remote__remote" "$(__sites__forges__url "$1")"
    git_authorize_host "$__sites__forges__remote__host" "$(@get "$1" '.user' '')" "$__sites__forges__remote__token"
  fi

  printf '%s\n' "$__sites__forges__remote__remote"
}

: <<'DOC'
Prints the clone URL of the repository <forge> holds.

  __sites__forges__url '{"host": "https://gitlab.com", "owner": "creature-workshop/staging", "repo": "shellops"}'
    ->  https://gitlab.com/creature-workshop/staging/shellops.git
DOC
__sites__forges__url() {
  printf '%s/%s/%s.git\n' "$(@get "$1" '.host' '')" "$(@get "$1" '.owner' '')" "$(@get "$1" '.repo' '')"
}

: <<'DOC'
Prints the token in the variable <forge> names. Fails, naming the variable,
when the forge names none or the variable is unset: a push to a forge with a
host never goes unauthenticated.
DOC
__sites__forges__token() {
  __sites__forges__token__env="$(@get "$1" '.token_env' '')"

  if ! @defined "$__sites__forges__token__env"; then
    error "site: a forge with a host names the variable its token is in, and this one does not: $1"
    return 1
  fi

  __sites__forges__token__token="$(eval "printf '%s' \"\${$__sites__forges__token__env:-}\"")"
  if ! @defined "$__sites__forges__token__token"; then
    error "site: $__sites__forges__token__env is unset; cannot push to $(__sites__forges__name "$1")."
    return 1
  fi

  printf '%s\n' "$__sites__forges__token__token"
}
