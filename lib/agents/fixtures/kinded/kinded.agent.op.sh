#!/usr/bin/env bash

:<<'DOC'
A kinded adaptor for the agents tests: the full @agent contract with every
role answering the least it can, so a suite can scan, load and register an
adaptor with no provider behind it.
DOC
@agent.kinded() {
  @token_env_name() { printf 'KINDED_KEY\n'; }
  @run() { @obj '.agent_id' k1 '.run_id' r1 '.url' ''; }
  @followup() { @obj '.run_id' r2; }
  @get_run() { @obj '.status' FINISHED '.result' 'done' '.reviews' "$(@arr)"; }
  @list_agents() { @arr; }
  @list_runs() { @arr; }
  @cancel() { @obj '.id' "$3"; }
  @archive() { @obj '.id' "$2"; }
  @artifacts() { @arr; }
  @list_models() { @arr; }
}
