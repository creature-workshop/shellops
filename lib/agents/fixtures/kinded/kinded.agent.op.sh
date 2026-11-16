#!/usr/bin/env bash

:<<'DOC'
A kinded adaptor for the agents tests: the full @agent contract with every
method answering the least it can, so a suite can scan, load and register an
adaptor with no provider behind it.
DOC
@agent.kinded() {
  @token_env_name() { printf 'KINDED_KEY\n'; }
  @run() { @obj __run__out '.agent_id' k1 '.run_id' r1 '.url' ''; println "$__run__out"; }
  @followup() { @obj __followup__out '.run_id' r2; println "$__followup__out"; }
  @get_run() { @arr __agent_kinded__arr_1; @obj __get_run__out '.status' FINISHED '.result' 'done' '.reviews' "$__agent_kinded__arr_1"; println "$__get_run__out"; }
  @list_agents() { @arr __list_agents__out; println "$__list_agents__out"; }
  @list_runs() { @arr __list_runs__out; println "$__list_runs__out"; }
  @cancel() { @obj __cancel__out '.id' "$3"; println "$__cancel__out"; }
  @archive() { @obj __archive__out '.id' "$2"; println "$__archive__out"; }
  @artifacts() { @arr __artifacts__out; println "$__artifacts__out"; }
  @list_models() { @arr __list_models__out; println "$__list_models__out"; }
}
