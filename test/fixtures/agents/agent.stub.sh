#!/bin/sh
set -u

: <<'DOC'
A stand-in for the Cursor CLI, for the cursor-cli adaptor's suite. Records
every invocation's arguments, one line each, in AGENT_STUB_LOG, and the key
it was handed beside it. Answers create-chat by keeping its pid in
AGENT_STUB_LOG.chat_pid, printing AGENT_STUB_CHAT and then reading stdin to
its end, as the CLI does, keeping what it read in AGENT_STUB_LOG.stdin, and when
AGENT_STUB_CHAT_HOLDS is set keeps running after the id until it is ended,
as the CLI does; answers models with
AGENT_STUB_MODELS; and answers a headless run by waiting for the file
AGENT_STUB_RELEASE when one is named, printing AGENT_STUB_REPLY and exiting
AGENT_STUB_EXIT.
DOC

printf '%s\n' "$*" >> "$AGENT_STUB_LOG"
printf '%s\n' "${CURSOR_API_KEY:-}" > "$AGENT_STUB_LOG.key"

case "$1" in
  create-chat)
    # The adaptor ends the CLI once it has read the id, so the pid is on
    # disk before the id is printed or the test may never see it.
    printf '%s\n' "$$" > "$AGENT_STUB_LOG.chat_pid"
    printf '%s\n' "${AGENT_STUB_CHAT:-chat-1}"
    cat > "$AGENT_STUB_LOG.stdin"
    if [ -n "${AGENT_STUB_CHAT_HOLDS:-}" ]; then
      while :; do
        sleep 1
      done
    fi
    ;;
  models)
    printf '%s\n' "${AGENT_STUB_MODELS:-No models available for this account.}"
    ;;
  *)
    if [ -n "${AGENT_STUB_RELEASE:-}" ]; then
      while [ ! -f "$AGENT_STUB_RELEASE" ]; do
        sleep 0.05
      done
    fi
    printf '%s\n' "${AGENT_STUB_REPLY:-done}"
    exit "${AGENT_STUB_EXIT:-0}"
    ;;
esac
