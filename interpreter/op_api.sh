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

# --- Metadata calls ---

@note() {
  __reg_notes["$__cur_op"]+="$1 "
}

# DSL metadata: record the infix contract (precedence + symbol) so
# interpreter_dump_registry_json can serialize the operator the basic fixture's `==` branch needs.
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
