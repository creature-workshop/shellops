# shellcheck shell=bash

@result() {
  __shellops_interpreter__ensure_output_scope
  printf '%s\n' "$__current_result"
}

@result.get() {
  local path="$1"

  __shellops_interpreter__ensure_output_scope
  jq -cr ".$path" <<< "$__current_result"
}

@in() {
  printf '%s\n' "${__in_values[$1]}"
}

@return() {
  printf '%s\n' "$@"
}

@return.out() {
  __shellops_interpreter__ensure_output_scope
  @return "$__current_result"
}

@throw() {
  __current_result='{}'
  printf 'ERROR: %s\n' "$*" >&2
  return 1
}

@note() {
  __reg_notes["$__cur_op"]+="$1 "
}

:<<'PUB_FUN'
Declares that the op being registered reads as an infix operator, at the
precedence $1 when the declaration names one. The registry carries the
declaration to the engine, which needs it to parse a call written in operator
position.

args:
  $1  The operator's precedence (optional)
PUB_FUN
@infix() {
  __reg_infix["$__cur_op"]=true
  if (( $# >= 1 )); then
    __reg_precedence["$__cur_op"]="$1"
  fi
}
@symbol() { __reg_symbol["$__cur_op"]="$1"; }
@remote() { :; }
@dangerous() { :; }
@imperative() { :; }
