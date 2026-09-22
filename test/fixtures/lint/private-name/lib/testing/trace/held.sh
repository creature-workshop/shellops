: <<'DOC'
A private name __nope__ written in a heredoc is prose.
DOC
__testing__trace__read() {
  @let "$1" __elsewhere__ major minor
  @unlet __elsewhere__ major minor
}
__nope__kept=1 # private-name-check: allow -- the one spelling the rule does not fit
